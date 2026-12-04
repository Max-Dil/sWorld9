-- game/services/user/admin/login_codes/issue.lua
local logs = require("luhtp.logs")
local uuid = require("libs.uuid")
local state = require("services.user.admin.login_codes.state")
local get_ttl = require("services.user.admin.login_codes.get_ttl")
local purge = require("services.user.admin.login_codes.purge")

local issue = function (admin_id, user_id, username, incognito)
    if type(admin_id) ~= "number" or admin_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/user/admin/login_codes/issue.lua] Не валидный id администратора. admin_id: %s, тип: %s",
                tostring(admin_id), type(admin_id)))
        return nil, "admin.access_denied"
    end

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/user/admin/login_codes/issue.lua] Не валидный user_id. admin_id: %d, user_id: %s, тип: %s",
                admin_id, tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    local ttl = get_ttl()
    local now = os.time()

    purge(now)

    local code = "A" .. uuid()

    state.codes[code] = {
        admin_id = admin_id,
        user_id = user_id,
        username = type(username) == "string" and username ~= "" and username or nil,
        incognito = incognito ~= false,
        expires = now + ttl
    }

    logs:write("info", string.format(
        "[services/user/admin/login_codes/issue.lua] Создан код входа на аккаунт. admin_id: %d, user_id: %d, ttl: %d, инкогнито: %s",
            admin_id, user_id, ttl, tostring(incognito ~= false)))

    return code
end

return issue