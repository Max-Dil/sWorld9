-- game/services/ai/settings/set_userdata.lua
local logs = require("luhtp.logs")
local ai_conversation_set_userdata = require("services.ai.conversation.set_userdata")

local set_userdata = function (user_id, conversation_id, include_userdata)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/settings/set_userdata.lua] ID пользователя должен быть целым числом. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "ai.conversation_invalid"
    end

    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/settings/set_userdata.lua] ID диалога должен быть целым числом. User_ID: %d, Conversation_ID: %s, Тип: %s",
                user_id, tostring(conversation_id), type(conversation_id)))
        return nil, "ai.conversation_invalid"
    end

    if type(include_userdata) ~= "boolean" then
        logs:write("warning",
            string.format("[services/ai/settings/set_userdata.lua] Флаг данных игрока должен быть булевым значением. User_ID: %d, Include_Userdata: %s, Тип: %s",
                user_id, tostring(include_userdata), type(include_userdata)))
        return nil, "ai.settings_invalid"
    end

    local ok, err = ai_conversation_set_userdata(user_id, conversation_id, include_userdata)

    if not ok then
        logs:write("error",
            string.format("[services/ai/settings/set_userdata.lua] Не удалось изменить флаг данных игрока. User_ID: %d, Conversation_ID: %d, Ошибка: %s",
                user_id, conversation_id, tostring(err)))
        return nil, err
    end

    logs:write("info",
        string.format("[services/ai/settings/set_userdata.lua] Флаг данных игрока изменен. User_ID: %d, Conversation_ID: %d, Значение: %s",
            user_id, conversation_id, tostring(include_userdata)))

    return true
end

return set_userdata