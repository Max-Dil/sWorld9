-- game/services/ai/usage.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local states_limit = require("states.ai.limit")

local day_now = function ()
    return tonumber(os.date("%Y%m%d"))
end

local is_valid_ip = function (ip)
    return type(ip) == "string" and ip ~= "" and ip ~= "unknown"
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

local get_ip = function (ip)
    if not is_valid_ip(ip) then
        logs:write("warning", string.format(
            "[services/ai/usage.lua] Некорректный ip. ip: %s", tostring(ip)))
        return nil, "ai.usage_failed"
    end

    local stmt, err = sqlite:prepare([[
        SELECT bytes
        FROM ai_usage_ip
        WHERE ip = ? AND day = ?
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/ai/usage.lua] Не удалось подготовить запрос использования по ip. ip: %s, ошибка: %s",
                ip, tostring(err or sqlite:errmsg())))
        return nil, "ai.usage_failed"
    end

    stmt:bind_values(ip, day_now())
    local res = stmt:step()

    if res == sqlite.ROW then
        return stmt:get_value(0)
    elseif res == sqlite.DONE then
        return 0
    else
        logs:write("error", string.format(
            "[services/ai/usage.lua] Ошибка чтения использования по ip. ip: %s, код: %s, ошибка: %s",
                ip, tostring(res), tostring(sqlite:errmsg())))
        return nil, "ai.usage_failed"
    end
end

local add_ip = function (ip, bytes)
    if not is_valid_ip(ip) then
        logs:write("warning", string.format(
            "[services/ai/usage.lua] Некорректный ip. ip: %s", tostring(ip)))
        return nil, "ai.usage_failed"
    end

    if type(bytes) ~= "number" or bytes < 0 then
        logs:write("warning", string.format(
            "[services/ai/usage.lua] Некорректный размер. ip: %s, bytes: %s",
                ip, tostring(bytes)))
        return nil, "ai.usage_failed"
    end

    local res, err = sqlite:execute([[
        INSERT INTO ai_usage_ip (ip, day, bytes)
        VALUES (?, ?, ?)
        ON CONFLICT (ip, day) DO UPDATE
        SET bytes = bytes + excluded.bytes
    ]], ip, day_now(), bytes)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/ai/usage.lua] Не удалось обновить использование по ip. ip: %s, код: %s, ошибка: %s",
                ip, tostring(res), tostring(err or sqlite:errmsg())))
        return nil, "ai.usage_failed"
    end

    return true
end

local exports = {}

exports.day_now = day_now
exports.limit_for = limit_for
exports.is_valid_ip = is_valid_ip
exports.get = get
exports.get_ip = get_ip
exports.add = add
exports.add_ip = add_ip

return exports