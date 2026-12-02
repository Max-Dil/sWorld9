-- game/services/bots/context/load_direct_chats.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local bots_context_load_messages = require("services.bots.context.load_messages")
local bots_context_mark_read = require("services.bots.context.mark_read")

local load_direct_chats = function (user_id, read_ids)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/context/load_direct_chats.lua] Некорректный id игрока. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "bots.user_id_invalid"
    end

    if read_ids ~= nil and type(read_ids) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/context/load_direct_chats.lua] Параметр read_ids должен быть таблицей. User_ID: %d, Тип: %s",
                user_id, type(read_ids)))
        return nil, "bots.read_ids_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT cm.conversation_id
        FROM conversation_members cm
        JOIN conversations c ON c.id = cm.conversation_id
        WHERE c.kind = 'direct' AND cm.user_id = ? AND cm.unread > 0
        ORDER BY cm.conversation_id ASC
        LIMIT 30
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/bots/context/load_direct_chats.lua] Не удалось подготовить запрос диалогов. User_ID: %d, Ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(user_id)

    local chats = {}

    for row in stmt:nrows() do
        local conversation_id = row.conversation_id

        if type(conversation_id) == "number" then
            local peer_stmt, peer_err = sqlite:prepare([[
                SELECT user_id FROM conversation_members
                WHERE conversation_id = ? AND user_id != ?
                LIMIT 1
            ]])

            local peer_id = nil

            if peer_stmt then
                peer_stmt:bind_values(conversation_id, user_id)

                if peer_stmt:step() == sqlite.ROW then
                    peer_id = peer_stmt:get_value(0)
                end
            else
                logs:write("error",
                    string.format("[services/bots/context/load_direct_chats.lua] Не удалось подготовить запрос собеседника. Conversation_ID: %d, Ошибка: %s",
                        conversation_id, tostring(peer_err or sqlite:errmsg())))
            end

            local messages_list, messages_err = bots_context_load_messages(conversation_id, 5)

            if not messages_list then
                logs:write("error",
                    string.format("[services/bots/context/load_direct_chats.lua] Не удалось загрузить сообщения диалога. Conversation_ID: %d, Ошибка: %s",
                        conversation_id, tostring(messages_err)))
                messages_list = {}
            end

            chats[#chats + 1] = {
                conversation_id = conversation_id,
                peer_id = peer_id,
                messages = messages_list
            }

            if read_ids then
                read_ids[#read_ids + 1] = conversation_id
            else
                local marked, mark_err = bots_context_mark_read(conversation_id, user_id)

                if not marked then
                    logs:write("error",
                        string.format("[services/bots/context/load_direct_chats.lua] Не удалось отметить диалог прочитанным. Conversation_ID: %d, User_ID: %d, Ошибка: %s",
                            conversation_id, user_id, tostring(mark_err)))
                end
            end
        end
    end

    return chats
end

return load_direct_chats