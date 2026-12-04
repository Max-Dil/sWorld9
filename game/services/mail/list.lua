-- game/services/mail/list.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local utf8 = require("libs.utf8")

local list = function (user_id, page, limit)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/mail/list.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "mail.list_failed"
    end

    if page ~= nil and (type(page) ~= "number" or page % 1 ~= 0 or page < 1) then
        logs:write("warning", string.format(
            "[services/mail/list.lua] Некорректный номер страницы. page: %s, тип: %s",
                tostring(page), type(page)))
        return nil, "mail.page_invalid"
    end

    if limit ~= nil and (type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1 or limit > 100) then
        logs:write("warning", string.format(
            "[services/mail/list.lua] Некорректный лимит страницы. limit: %s, тип: %s",
                tostring(limit), type(limit)))
        return nil, "mail.limit_invalid"
    end

    page = page or 1
    limit = limit or 20

    local stmt, err = sqlite:prepare([[
        SELECT
            c.id       AS conversation_id,
            c.kind     AS kind,
            m.kind     AS last_kind,
            m.subject  AS last_subject,
            m.body     AS last_body,
            m.from_name AS last_from_name,
            m.sender_id AS last_sender_id,
            m.created_at AS last_at,
            cm.unread  AS unread
        FROM conversation_members cm
        JOIN conversations c ON c.id = cm.conversation_id
        LEFT JOIN messages m ON m.id = (
            SELECT id FROM messages
            WHERE conversation_id = c.id
            ORDER BY id DESC
            LIMIT 1
        )
        WHERE cm.user_id = ?
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/mail/list.lua] Не удалось подготовить запрос списка диалогов. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "mail.list_failed"
    end

    stmt:bind_values(user_id)

    local rows = {}
    local total = 0
    local unread_total = 0

    for row in stmt:nrows() do
        total = total + 1
        rows[total] = row

        if type(row.unread) == "number" then
            unread_total = unread_total + row.unread
        end
    end

    local get_peer = function (conversation_id, kind)
        if kind == "system" then
            return nil, "Администрация"
        end

        if kind == "ai" then
            return nil, nil
        end

        if kind == "clan" then
            local cstmt, cerr = sqlite:prepare([[
                SELECT name
                FROM clans
                WHERE chat_conversation_id = ?
                LIMIT 1
            ]])

            if not cstmt then
                logs:write("error", string.format(
                    "[services/mail/list.lua] Не удалось подготовить запрос клана. ошибка: %s",
                        tostring(cerr or sqlite:errmsg())))
                return nil, nil
            end

            cstmt:bind_values(conversation_id)

            if cstmt:step() == sqlite.ROW then
                return nil, cstmt:get_value(0)
            end

            return nil, nil
        end

        local pstmt, perr = sqlite:prepare([[
            SELECT u.id, u.username
            FROM conversation_members cm
            JOIN users u ON u.id = cm.user_id
            WHERE cm.conversation_id = ? AND cm.user_id != ?
            LIMIT 1
        ]])

        if not pstmt then
            logs:write("error", string.format(
                "[services/mail/list.lua] Не удалось подготовить запрос собеседника. ошибка: %s",
                    tostring(perr or sqlite:errmsg())))
            return nil, nil
        end

        pstmt:bind_values(conversation_id, user_id)
        local res = pstmt:step()

        if res == sqlite.ROW then
            return pstmt:get_value(0), pstmt:get_value(1)
        end

        return nil, nil
    end

    local chats = {}
    local n_chats = 0

    for i = 1, total do
        local row = rows[i]
        local conversation_id = row.conversation_id
        local kind = row.kind

        if type(conversation_id) == "number" then
            local peer_id, peer_name = get_peer(conversation_id, kind)

            if peer_name == nil and kind == "system" then
                peer_name = "Администрация"
            end

            if peer_name == nil or peer_name == "" then
                peer_name = nil
            end

            local model_id = nil

            if kind == "ai" then
                local astmt, aerr = sqlite:prepare([[
                    SELECT model_id
                    FROM ai_conversations
                    WHERE conversation_id = ? AND user_id = ?
                    LIMIT 1
                ]])

                if not astmt then
                    logs:write("error", string.format(
                        "[services/mail/list.lua] Не удалось подготовить запрос ИИ-диалога. ошибка: %s",
                            tostring(aerr or sqlite:errmsg())))
                else
                    astmt:bind_values(conversation_id, user_id)

                    if astmt:step() == sqlite.ROW then
                        model_id = astmt:get_value(0)
                    end
                end
            end

            local clan_member = false

            if kind == "clan" then
                local mstmt, merr = sqlite:prepare([[
                    SELECT 1
                    FROM clan_members cm
                    JOIN clans c2 ON c2.id = cm.clan_id
                    WHERE c2.chat_conversation_id = ? AND cm.user_id = ? AND cm.role != 'ex'
                    LIMIT 1
                ]])

                if not mstmt then
                    logs:write("error", string.format(
                        "[services/mail/list.lua] Не удалось подготовить запрос членства в клане. ошибка: %s",
                            tostring(merr or sqlite:errmsg())))
                else
                    mstmt:bind_values(conversation_id, user_id)
                    clan_member = mstmt:step() == sqlite.ROW
                end
            end

            local last_body = row.last_body

            if type(last_body) == "string" and #last_body > 80 then
                last_body = utf8.cut(last_body, 80) .. "…"
            end

            n_chats = n_chats + 1
            chats[n_chats] = {
                conversation_id = conversation_id,
                kind = kind,
                peer_id = peer_id,
                peer_name = peer_name,
                model_id = model_id,
                clan_member = clan_member,
                last_kind = row.last_kind,
                last_subject = row.last_subject,
                last_body = last_body,
                last_at = row.last_at or 0,
                unread = type(row.unread) == "number" and row.unread or 0
            }
        end
    end

    local unread_chats = {}
    local read_chats = {}
    local n_unread = 0
    local n_read = 0

    for i = 1, n_chats do
        local chat = chats[i]

        if chat.unread > 0 then
            n_unread = n_unread + 1
            unread_chats[n_unread] = chat
        else
            n_read = n_read + 1
            read_chats[n_read] = chat
        end
    end

    local sort_by_time = function (a, b)
        return (a.last_at or 0) > (b.last_at or 0)
    end

    table.sort(unread_chats, sort_by_time)
    table.sort(read_chats, sort_by_time)

    for i = 1, n_read do
        unread_chats[n_unread + i] = read_chats[i]
    end

    local pages = math.max(1, math.ceil(n_chats / limit))

    if page > pages then
        page = pages
    end

    local offset = (page - 1) * limit
    local finish = math.min(offset + limit, n_chats)

    local paged = {}
    local n_paged = 0

    for i = offset + 1, finish do
        n_paged = n_paged + 1
        paged[n_paged] = unread_chats[i]
    end

    return {
        unread_total = unread_total,
        chats = paged
    }
end

return list