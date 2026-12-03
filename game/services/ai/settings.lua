-- game/services/ai/settings.lua
local logs = require("luhtp.logs")
local ai_conversation_set_userdata = require("services.ai.conversation.set_userdata")
local ai_conversation_set_model = require("services.ai.conversation.set_model")
local ai_active_get = require("services.ai.active.get")

local set_userdata = function (user_id, conversation_id, include_userdata)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/ai/settings.lua] Некорректные id. user_id: %s, conversation_id: %s",
                tostring(user_id), tostring(conversation_id)))
        return nil, "ai.conversation_invalid"
    end

    if type(include_userdata) ~= "boolean" then
        logs:write("warning", string.format(
            "[services/ai/settings.lua] Некорректный флаг данных игрока. user_id: %d, тип: %s",
                user_id, type(include_userdata)))
        return nil, "ai.settings_invalid"
    end

    local ok, err = ai_conversation_set_userdata(user_id, conversation_id, include_userdata)

    if not ok then
        return nil, err
    end

    logs:write("info", string.format(
        "[services/ai/settings.lua] Флаг данных игрока изменен. user_id: %d, conversation_id: %d, значение: %s",
            user_id, conversation_id, tostring(include_userdata)))

    return true
end

local set_model = function (user_id, conversation_id, model_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or type(conversation_id) ~= "number" or conversation_id % 1 ~= 0
        or type(model_id) ~= "number" or model_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/ai/settings.lua] Некорректные параметры. user_id: %s, conversation_id: %s, model_id: %s",
                tostring(user_id), tostring(conversation_id), tostring(model_id)))
        return nil, "ai.model_invalid"
    end

    if ai_active_get(user_id) then
        logs:write("warning", string.format(
            "[services/ai/settings.lua] Нельзя менять модель во время генерации. user_id: %d", user_id))
        return nil, "ai.busy"
    end

    local ok, err = ai_conversation_set_model(user_id, conversation_id, model_id)

    if not ok then
        return nil, err
    end

    return true
end

local exports = {}

exports.set_userdata = set_userdata
exports.set_model = set_model

return exports