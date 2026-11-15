-- main/rest/http/routers/user/user.lua
local profile = require("rest.http.routers.user.endpoints.profile")
local telegram = require("rest.http.routers.user.endpoints.telegram")
local logout = require("rest.http.routers.user.endpoints.logout")

local user = function (app)
    local group = app:group("/user")
    group:get("/profile", profile)
    group:post("/telegram", telegram)
    group:post("/logout", logout)
end

return user