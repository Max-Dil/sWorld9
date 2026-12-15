-- game/services/chat/command/duration.lua
local logs = require("luhtp.logs")

local units = {
    s = 1,
    m = 60,
    h = 3600,
    d = 86400
}

local default_seconds = 86400
local max_seconds = 30 * 86400

local duration = function (token)
    if token == nil then
        return default_seconds
    end

    if type(token) ~= "string" then
        return nil
    end

    if token == "" then
        return nil
    end

    local amount_text = token:sub(1, -2)
    local unit = token:sub(-1)
    local amount = tonumber(amount_text)
    local multiplier = units[unit]

    if not multiplier then
        amount = tonumber(token)
        multiplier = units.m
    end

    if not amount or amount <= 0 or amount % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/chat/command/duration.lua] Некорректная длительность. token: %s",
                tostring(token)))
        return nil
    end

    local seconds = amount * multiplier

    if seconds > max_seconds then
        seconds = max_seconds
    end

    return seconds
end

return duration
