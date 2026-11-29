-- main/rest/http/routers/auth/auth.lua
local register = require("rest.http.routers.auth.endpoints.register")
local login = require("rest.http.routers.auth.endpoints.login")
local guest = require("rest.http.routers.auth.endpoints.guest")
local captcha_status = require("rest.http.routers.auth.endpoints.captcha_status")

local auth = function (app)
    local group = app:group("/auth")
    group:post("/register", register)
    group:post("/login", login)
    group:post("/guest", guest)
    group:post("/captcha/status", captcha_status)
end

return auth