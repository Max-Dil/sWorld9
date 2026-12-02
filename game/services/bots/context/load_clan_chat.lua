-- game/services/bots/context/load_clan_chat.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local bots_context_load_messages = require("services.bots.context.load_messages")
local bots_context_mark_read = require("services.bots.context.mark_read")

local load_clan_chat = function (user_id, clan_id, read_ids)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/context/load_clan_chat.lua] Некорректный id игрока. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "bots.user_id_invalid"
    end

    if clan_id == nil then
        return nil
    end

    if type(clan_id) ~= "number" or clan_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/context/load_clan_chat.lua] Некорректный id клана. Clan_ID: %s, Тип: %s",
                tostring(clan_id), type(clan_id)))
        return nil, "bots.clan_id_invalid"
    end

    if read_ids ~= nil and type(read_ids) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/context/load_clan_chat.lua] Параметр read_ids должен быть таблицей. User_ID: %d, Тип: %s",
                user_id, type(read_ids)))
        return nil, "bots.read_ids_invalid"
    end

    local clan_stmt, clan_err = sqlite:prepare("SELECT chat_conversation_id FROM clans WHERE id = ?")

    if not clan_stmt then
        logs:write("error",
            string.format("[services/bots/context/load_clan_chat.lua] Не удалось подготовить запрос чата клана. Clan_ID: %d, Ошибка: %s",
                clan_id, tostring(clan_err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    clan_stmt:bind_values(clan_id)

    if clan_stmt:step() ~= sqlite.ROW then
        return nil
    end

    local conversation_id = clan_stmt:get_value(0)

    if type(conversation_id) ~= "number" then
        return nil
    end

    local unread_stmt, unread_err = sqlite:prepare([[
        SELECT unread FROM conversation_members
        WHERE conversation_id = ? AND user_id = ?
        LIMIT 1
    ]])

    if not unread_stmt then
        logs:write("error",
            string.format("[services/bots/context/load_clan_chat.lua] Не удалось подготовить запрос непрочитанных клана. Conversation_ID: %d, User_ID: %d, Ошибка: %s",
                conversation_id, user_id, tostring(unread_err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    unread_stmt:bind_values(conversation_id, user_id)

    if unread_stmt:step() ~= sqlite.ROW or unread_stmt:get_value(0) == 0 then
        return nil
    end

    local messages_list, messages_err = bots_context_load_messages(conversation_id, 5)

    if not messages_list then
        logs:write("error",
            string.format("[services/bots/context/load_clan_chat.lua] Не удалось загрузить сообщения клана. Conversation_ID: %d, Ошибка: %s",
                conversation_id, tostring(messages_err)))
        return nil, messages_err
    end

    if read_ids then
        read_ids[#read_ids + 1] = conversation_id
    else
        local marked, mark_err = bots_context_mark_read(conversation_id, user_id)

        if not marked then
            logs:write("error",
                string.format("[services/bots/context/load_clan_chat.lua] Не удалось отметить чат клана прочитанным. Conversation_ID: %d, User_ID: %d, Ошибка: %s",
                    conversation_id, user_id, tostring(mark_err)))
        end
    end

    return messages_list
end

return load_clan_chat