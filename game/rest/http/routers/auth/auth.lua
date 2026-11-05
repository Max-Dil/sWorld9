-- game/rest/http/routers/auth/auth.lua
local connect = require("rest.http.routers.auth.endpoints.connect")
local profile = require("rest.http.routers.auth.endpoints.profile")

local auth = function (app)
    local group = app:group("/auth")
    group:get("/connect/:code", connect)
    group:get("/profile", profile)
end

return auth