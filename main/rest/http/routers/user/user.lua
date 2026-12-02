-- main/rest/http/routers/user/user.lua
local profile = require("rest.http.routers.user.endpoints.profile")
local telegram = require("rest.http.routers.user.endpoints.telegram")
local logout = require("rest.http.routers.user.endpoints.logout")
local email_get = require("rest.http.routers.user.endpoints.email_get")
local email_bind_request = require("rest.http.routers.user.endpoints.email_bind_request")
local email_bind_confirm = require("rest.http.routers.user.endpoints.email_bind_confirm")

local user = function (app)
    local group = app:group("/user")
    group:get("/profile", profile)
    group:post("/telegram", telegram)
    group:post("/logout", logout)

    local email = group:group("/email")
    email:get("", email_get)
    email:post("/bind", email_bind_request)
    email:post("/bind/confirm", email_bind_confirm)
end

return user