-- game/services/bots/good/log_action.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local good_constants = require("services.bots.good.constants")
local good_level_of = require("services.bots.good.level_of")

local log_action = function (bot_id, action_id, payload)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id <= 0 then
        logs:write("warning",
            string.format("[services/bots/good/log_action.lua] Некорректный id бота при записи действия. bot_id: %s, тип: %s",
                tostring(bot_id), type(bot_id)))
        return nil, "bots.id_invalid"
    end

    if type(action_id) ~= "string" or action_id:match("^[%a_][%w_]*$") == nil then
        logs:write("warning",
            string.format("[services/bots/good/log_action.lua] Некорректный id действия при записи. bot_id: %d, action_id: %s",
                bot_id, tostring(action_id)))
        return nil, "bots.action_invalid"
    end

    if type(payload) ~= "table" then
        payload = {}
    end

    local ok, encoded = pcall(cjson.encode, payload)

    if not ok or type(encoded) ~= "string" then
        logs:write("error",
            string.format("[services/bots/good/log_action.lua] Не удалось закодировать действие бота. bot_id: %d, action_id: %s, ошибка: %s",
                bot_id, action_id, tostring(encoded)))
        return nil, "bots.log_encode_failed"
    end

    if #encoded > good_constants.max_payload then
        logs:write("warning",
            string.format("[services/bots/good/log_action.lua] Действие бота слишком большое и не записано. bot_id: %d, action_id: %s, размер: %d",
                bot_id, action_id, #encoded))
        return nil, "bots.log_too_large"
    end

    local level, level_err = good_level_of(bot_id)

    if not level then
        return nil, level_err
    end

    logs:write(level, action_id .. "|" .. encoded)

    return true
end

return log_action