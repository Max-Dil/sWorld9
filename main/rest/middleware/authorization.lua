-- main/rest/middleware/authorization.lua
local session_get_id = require("services.user.session.get_id")
local logs = require("luhtp.logs")

local authorization = function (req, _, next)
    req.user_id = nil
    req.token = nil

    local header = req.headers.authorization

    if not header then
        return next()
    end

    local prefix = "Bearer "
    local token_start = string.find(header, prefix, 1, true)

    if not token_start or token_start ~= 1 then
        return next()
    end

    local token = string.sub(header, #prefix + 1)

    if token == "" or #token > 43 then
        return next()
    end

    local user_id, err = session_get_id(token)

    if not user_id then
        logs:write("warning", string.format(
            "[rest/middleware/authorization] Не удалось проверить сессию. error: %s",
                tostring(err)))
        return next()
    end

    req.user_id = user_id
    req.token = token

    next()
end

return authorization
