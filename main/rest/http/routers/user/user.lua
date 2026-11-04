-- main/rest/http/routers/user/user.lua
local profile = require("rest.http.routers.user.endpoints.profile")
local telegram = require("rest.http.routers.user.endpoints.telegram")

local user = function (app)
    local group = app:group("/user")
    group:get("/profile", profile)
    group:post("/telegram", telegram)
end

return user
