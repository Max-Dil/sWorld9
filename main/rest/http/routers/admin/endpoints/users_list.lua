-- main/rest/http/routers/admin/endpoints/users_list.lua
local user_list = require("services.user.list")
local session_get_token = require("services.user.session.get_token")
local logs = require("luhtp.logs")

local users_list = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"

    local page = tonumber(req.query.page)
    local limit = tonumber(req.query.limit)

    local result, err = user_list(page, limit)

    if not result then
        logs:write("error", string.format(
            "[main.rest.http.routers.admin.endpoints.users_list] Не удалось получить список пользователей. error: %s, Host: %s",
                tostring(err), host))
        return res:status(500):json({message = err or "Не удалось получить список пользователей"})
    end

    for _, user in ipairs(result.users) do
        local token, tok_err = session_get_token(user.id)
        user.session_active = token ~= nil
        if tok_err then
            user.session_active = false
        end
    end

    return res:status(200):json(result)
end

return users_list
