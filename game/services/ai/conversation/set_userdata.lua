-- game/services/ai/conversation/set_userdata.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local ai_conversation_get_row = require("services.ai.conversation.get_row")

local set_userdata = function (user_id, conversation_id, include_userdata)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/conversation/set_userdata.lua] Некорректные id. user_id: %s, conversation_id: %s",
                tostring(user_id), tostring(conversation_id)))
        return nil, "ai.conversation_invalid"
    end

    if type(include_userdata) ~= "boolean" then
        logs:write("warning",
            string.format("[services/ai/conversation/set_userdata.lua] Некорректный флаг данных игрока. user_id: %d, тип: %s",
                user_id, type(include_userdata)))
        return nil, "ai.settings_invalid"
    end

    local row, err = ai_conversation_get_row(user_id, conversation_id)

    if not row then
        return nil, err
    end

    local res, uerr = sqlite:execute(
        "UPDATE ai_conversations SET include_userdata = ? WHERE conversation_id = ? AND user_id = ?",
        include_userdata and 1 or 0, conversation_id, user_id)

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/ai/conversation/set_userdata.lua] Не удалось изменить флаг данных. conversation_id: %d, ошибка: %s",
                conversation_id, tostring(uerr or sqlite:errmsg())))
        return nil, "ai.settings_failed"
    end

    logs:write("info",
        string.format("[services/ai/conversation/set_userdata.lua] Флаг данных игрока изменен. user_id: %d, conversation_id: %d, include_userdata: %s",
            user_id, conversation_id, tostring(include_userdata)))

    return true
end

return set_userdata