-- main/rest/http/routers/auth/auth.lua
local register = require("rest.http.routers.auth.endpoints.register")
local login = require("rest.http.routers.auth.endpoints.login")
local guest = require("rest.http.routers.auth.endpoints.guest")
local captcha_status = require("rest.http.routers.auth.endpoints.captcha_status")
local password_reset_request = require("rest.http.routers.auth.endpoints.password_reset_request")
local password_reset_verify = require("rest.http.routers.auth.endpoints.password_reset_verify")
local password_reset_confirm = require("rest.http.routers.auth.endpoints.password_reset_confirm")
local admin_key = require("rest.http.routers.auth.endpoints.admin_key")

local auth = function (app)
    local group = app:group("/auth")
    group:post("/register", register)
    group:post("/login", login)
    group:post("/guest", guest)
    group:post("/captcha/status", captcha_status)

    local password = group:group("/password")
    password:post("/reset/request", password_reset_request)
    password:post("/reset/verify", password_reset_verify)
    password:post("/reset/confirm", password_reset_confirm)

    local admin = group:group("/admin")
    admin:post("/key", admin_key)
end

return auth