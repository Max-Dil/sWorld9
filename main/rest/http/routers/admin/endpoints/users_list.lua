-- main/rest/http/routers/admin/endpoints/users_list.lua
local user_list = require("services.user.list")
local session_get_token = require("services.user.session.get_token")
local logs = require("luhtp.logs")
local i18n = require("libs.i18n")

local users_list = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local t = i18n.translator(i18n.locale(req))

    local page = tonumber(req.query.page)
    local limit = tonumber(req.query.limit)
    local search = req.query.search
    local sort_by = req.query.sort_by
    local sort_order = req.query.sort_order
    local is_admin = req.query.is_admin
    local is_premium = req.query.is_premium

    local result, err = user_list(page, limit, search, sort_by, sort_order, is_admin, is_premium)

    if not result then
        logs:write("error", string.format(
            "[main.rest.http.routers.admin.endpoints.users_list] Не удалось получить список пользователей. error: %s, Host: %s",
                tostring(err), host))
        return res:status(500):json({code = err or "user.list_failed", message = t(err or "user.list_failed")})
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
