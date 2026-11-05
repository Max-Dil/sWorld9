-- main/rest/http/routers/server/server.lua
local all = require("rest.http.routers.server.endpoints.all")
local connect = require("rest.http.routers.server.endpoints.connect")
local auth = require("rest.http.routers.server.endpoints.auth")

local server = function (app)
    local group = app:group("/server")
    group:get("/all", all)
    group:get("/connect", connect)
    group:get("/auth/:code", auth)
end

return server
