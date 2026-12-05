-- game/services/mail/history.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local conversations_is_member = require("services.mail.conversations.is_member")
local user_is_premium = require("services.user.is_premium")
local ai_prompt = require("services.ai.prompt")
local ai_userdata_snapshot = require("services.ai.userdata.snapshot")
local ai_usage_get = require("services.ai.usage.get")
local ai_usage_limit_for = require("services.ai.usage.limit_for")
local states_ai_limit = require("states.ai.limit")

local get_conversation_meta = function (conversation_id)
    local stmt, err = sqlite:prepare([[
        SELECT kind
        FROM conversations
        WHERE id = ?
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/mail/history.lua] Не удалось подготовить запрос диалога. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "mail.history_failed"
    end

    stmt:bind_values(conversation_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return stmt:get_value(0)
    elseif res == sqlite.DONE then
        return nil, "mail.conversation_invalid"
    else
        logs:write("error", string.format(
            "[services/mail/history.lua] Ошибка чтения диалога. conversation_id: %d, код: %s, ошибка: %s",
                conversation_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "mail.history_failed"
    end
end

local get_peer = function (conversation_id, kind, user_id)
    if kind ~= "direct" then
        return nil
    end

    local stmt, err = sqlite:prepare([[
        SELECT u.id
        FROM conversation_members cm
        JOIN users u ON u.id = cm.user_id
        WHERE cm.conversation_id = ? AND cm.user_id != ?
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/mail/history.lua] Не удалось подготовить запрос собеседника. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil
    end

    stmt:bind_values(conversation_id, user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return stmt:get_value(0)
    end

    return nil
end

local history = function (user_id, conversation_id, page, limit)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/mail/history.lua] Некорректные id. user_id: %s, conversation_id: %s",
                tostring(user_id), tostring(conversation_id)))
        return nil, "mail.conversation_invalid"
    end

    if not conversations_is_member(user_id, conversation_id) then
        logs:write("warning", string.format(
            "[services/mail/history.lua] Игрок не является участником диалога. user_id: %d, conversation_id: %d",
                user_id, conversation_id))
        return nil, "mail.conversation_invalid"
    end

    if page ~= nil and (type(page) ~= "number" or page % 1 ~= 0 or page < 1) then
        logs:write("warning", string.format(
            "[services/mail/history.lua] Некорректный номер страницы. page: %s, тип: %s",
                tostring(page), type(page)))
        return nil, "mail.page_invalid"
    end

    if limit ~= nil and (type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1 or limit > 100) then
        logs:write("warning", string.format(
            "[services/mail/history.lua] Некорректный лимит страницы. limit: %s, тип: %s",
                tostring(limit), type(limit)))
        return nil, "mail.limit_invalid"
    end

    page = page or 1
    limit = limit or 20

    local kind, meta_err = get_conversation_meta(conversation_id)

    if not kind then
        return nil, meta_err
    end

    local peer_id = get_peer(conversation_id, kind, user_id)

    local ai_meta = nil

    if kind == "ai" then
        local astmt, aerr = sqlite:prepare([[
            SELECT model_id, include_userdata, spent
            FROM ai_conversations
            WHERE conversation_id = ? AND user_id = ?
            LIMIT 1
        ]])

        if not astmt then
            logs:write("error", string.format(
                "[services/mail/history.lua] Не удалось подготовить запрос ИИ-диалога. conversation_id: %d, ошибка: %s",
                    conversation_id, tostring(aerr or sqlite:errmsg())))
        else
            astmt:bind_values(conversation_id, user_id)

            if astmt:step() == sqlite.ROW then
                ai_meta = {
                    model_id = astmt:get_value(0),
                    include_userdata = astmt:get_value(1) == 1,
                    spent = astmt:get_value(2)
                }
            end
        end

        if ai_meta then
            ai_meta.context_limit = states_ai_limit.context

            local snapshot = ai_userdata_snapshot(user_id)

            if snapshot then
                local built = ai_prompt(conversation_id, user_id, ai_meta.include_userdata)

                if built then
                    ai_meta.context_bytes = built.bytes
                end
            end

            local usage_row, usage_err = ai_usage_get(user_id)

            if usage_row then
                local is_premium, premium_err = user_is_premium(user_id)
                local usage_limit, usage_limit_err = ai_usage_limit_for(is_premium)

                if is_premium == nil then
                    logs:write("warning",
                        string.format("[services/mail/history.lua] Не удалось получить статус премиума. User_ID: %d, Ошибка: %s",
                            user_id, tostring(premium_err)))
                end
                if not usage_limit then
                    logs:write("warning",
                        string.format("[services/mail/history.lua] Не удалось получить лимит использования. User_ID: %d, Ошибка: %s",
                            user_id, tostring(usage_limit_err)))
                else
                    ai_meta.usage_bytes = usage_row.bytes
                    ai_meta.usage_limit = usage_limit
                end
            else
                logs:write("warning",
                    string.format("[services/mail/history.lua] Не удалось получить статистику использования. User_ID: %d, Ошибка: %s",
                        user_id, tostring(usage_err)))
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
                "[services/mail/history.lua] Не удалось подготовить запрос членства в клане. ошибка: %s",
                    tostring(merr or sqlite:errmsg())))
        else
            mstmt:bind_values(conversation_id, user_id)
            clan_member = mstmt:step() == sqlite.ROW
        end
    end

    local count_stmt, cerr = sqlite:prepare(
        "SELECT COUNT(*) FROM messages WHERE conversation_id = ?")

    if not count_stmt then
        logs:write("error", string.format(
            "[services/mail/history.lua] Не удалось подготовить запрос количества. ошибка: %s",
                tostring(cerr or sqlite:errmsg())))
        return nil, "mail.history_failed"
    end

    count_stmt:bind_values(conversation_id)
    local count_res = count_stmt:step()
    local total = 0

    if count_res == sqlite.ROW then
        total = count_stmt:get_value(0)
    end

    local pages = math.max(1, math.ceil(total / limit))

    if page > pages then
        page = pages
    end

    local offset = (page - 1) * limit

    local stmt, err = sqlite:prepare([[
        SELECT id, sender_id, from_name, kind, subject, body, data, created_at
        FROM messages
        WHERE conversation_id = ?
        ORDER BY id DESC
        LIMIT ? OFFSET ?
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/mail/history.lua] Не удалось подготовить запрос сообщений. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "mail.history_failed"
    end

    stmt:bind_values(conversation_id, limit, offset)

    local msgs = {}
    local n_msgs = 0

    for row in stmt:nrows() do
        n_msgs = n_msgs + 1
        msgs[n_msgs] = row
    end

    local res, uerr = sqlite:execute([[
        UPDATE conversation_members
        SET unread = 0, last_read_at = ?
        WHERE conversation_id = ? AND user_id = ?
    ]], os.time(), conversation_id, user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/mail/history.lua] Не удалось сбросить непрочитанные. conversation_id: %d, user_id: %d, ошибка: %s",
                conversation_id, user_id, tostring(uerr or sqlite:errmsg())))
    end

    return {
        clan_member = clan_member,
        peer_id = peer_id,
        pages = pages,
        page = page,
        messages = msgs,
        model_id = ai_meta and ai_meta.model_id or nil,
        include_userdata = ai_meta and ai_meta.include_userdata or nil,
        spent = ai_meta and ai_meta.spent or nil,
        context_bytes = ai_meta and ai_meta.context_bytes or nil,
        context_limit = ai_meta and ai_meta.context_limit or nil,
        usage_bytes = ai_meta and ai_meta.usage_bytes or nil,
        usage_limit = ai_meta and ai_meta.usage_limit or nil
    }
end

return history