-- game/services/ai/active/start.lua
local logs = require("luhtp.logs")
local active = require("services.ai.active.active")

local start = function (user_id, request)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/ai/active/start.lua] Некорректный id игрока. user_id: %s", tostring(user_id)))
        return false
    end

    if active[user_id] then
        logs:write("warning", string.format(
            "[services/ai/active/start.lua] У игрока уже выполняется ИИ-запрос. user_id: %d", user_id))
        return false
    end

    active[user_id] = request
    return true
end

return start
