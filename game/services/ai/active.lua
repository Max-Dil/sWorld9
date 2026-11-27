-- game/services/ai/active.lua
local logs = require("luhtp.logs")

local active = {}

local start = function (user_id, request)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/ai/active.lua] Некорректный id игрока. user_id: %s", tostring(user_id)))
        return false
    end

    if active[user_id] then
        logs:write("warning", string.format(
            "[services/ai/active.lua] У игрока уже выполняется ИИ-запрос. user_id: %d", user_id))
        return false
    end

    active[user_id] = request
    return true
end

local get = function (user_id)
    if type(user_id) ~= "number" then
        return nil
    end

    return active[user_id]
end

local finish = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        return
    end

    active[user_id] = nil
end

local exports = {}

exports.start = start
exports.get = get
exports.finish = finish

return exports