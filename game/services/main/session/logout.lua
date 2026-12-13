-- game/services/main/session/logout.lua
local request = require("services.main.request")
local logs = require("luhtp.logs")

local logout = function (token)
    if type(token) ~= "string" or token == "" or #token > 43 then
        logs:write("warning",
            string.format("[services/main/session/logout.lua] Не валидный токен сессии. тип: %s",
                type(token)))
        return nil, "main.token_invalid"
    end

    local response, err = request("POST", "/server/exit", token, "{}")

    if not response then
        return nil, err
    end

    if response.status ~= 200 then
        logs:write("warning",
            string.format("[services/main/session/logout.lua] Main сервер отклонил выход. status: %s",
                tostring(response.status)))
        return nil, "session.end_failed"
    end

    logs:write("info", "[services/main/session/logout.lua] Сессия игрока завершена на main сервере")

    return true
end

return logout