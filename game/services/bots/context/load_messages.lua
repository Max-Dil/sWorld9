-- game/services/bots/context/load_messages.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local load_messages = function (conversation_id, limit)
    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/context/load_messages.lua] Некорректный id диалога. Conversation_ID: %s, Тип: %s",
                tostring(conversation_id), type(conversation_id)))
        return nil, "bots.conversation_id_invalid"
    end

    if type(limit) ~= "number" or limit % 1 ~= 0 or limit <= 0 then
        logs:write("warning",
            string.format("[services/bots/context/load_messages.lua] Некорректный лимит сообщений. Limit: %s, Тип: %s",
                tostring(limit), type(limit)))
        return nil, "bots.limit_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT sender_id, body
        FROM messages
        WHERE conversation_id = ?
        ORDER BY id DESC
        LIMIT ?
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/bots/context/load_messages.lua] Не удалось подготовить запрос сообщений. Conversation_ID: %d, Ошибка: %s",
                conversation_id, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(conversation_id, limit)

    local messages_list = {}

    for row in stmt:nrows() do
        messages_list[#messages_list + 1] = row
    end

    local count = #messages_list

    for i = 1, math.floor(count / 2) do
        local j = count + 1 - i
        messages_list[i], messages_list[j] = messages_list[j], messages_list[i]
    end

    return messages_list
end

return load_messages