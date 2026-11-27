-- game/services/ai/usage.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local states_limit = require("states.ai.limit")

local day_now = function ()
    return tonumber(os.date("%Y%m%d"))
end

local limit_for = function (is_premium)
    if is_premium then
        return states_limit.daily_premium
    end

    return states_limit.daily
end

local get = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/ai/usage.lua] Некорректный id игрока. user_id: %s", tostring(user_id)))
        return nil, "ai.usage_failed"
    end

    local stmt, err = sqlite:prepare([[
        SELECT bytes, spent, requests
        FROM ai_usage
        WHERE user_id = ? AND day = ?
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/ai/usage.lua] Не удалось подготовить запрос использования. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "ai.usage_failed"
    end

    stmt:bind_values(user_id, day_now())
    local res = stmt:step()

    if res == sqlite.ROW then
        return {
            bytes = stmt:get_value(0),
            spent = stmt:get_value(1),
            requests = stmt:get_value(2)
        }
    elseif res == sqlite.DONE then
        return {
            bytes = 0,
            spent = 0,
            requests = 0
        }
    else
        logs:write("error", string.format(
            "[services/ai/usage.lua] Ошибка чтения использования. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "ai.usage_failed"
    end
end

local add = function (user_id, bytes, spent, requests)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or type(bytes) ~= "number" or bytes < 0
        or type(spent) ~= "number" or spent < 0
        or type(requests) ~= "number" or requests < 0 or requests % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/ai/usage.lua] Некорректные параметры. user_id: %s, bytes: %s, spent: %s, requests: %s",
                tostring(user_id), tostring(bytes), tostring(spent), tostring(requests)))
        return nil, "ai.usage_failed"
    end

    local res, err = sqlite:execute([[
        INSERT INTO ai_usage (user_id, day, bytes, spent, requests)
        VALUES (?, ?, ?, ?, ?)
        ON CONFLICT (user_id, day) DO UPDATE
        SET bytes = bytes + excluded.bytes,
            spent = spent + excluded.spent,
            requests = requests + excluded.requests
    ]], user_id, day_now(), bytes, spent, requests)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/ai/usage.lua] Не удалось обновить использование. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), tostring(err or sqlite:errmsg())))
        return nil, "ai.usage_failed"
    end

    return true
end

local exports = {}

exports.day_now = day_now
exports.limit_for = limit_for
exports.get = get
exports.add = add

return exports