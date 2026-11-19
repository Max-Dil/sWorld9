-- main/rest/http/routers/server/server.lua
local all = require("rest.http.routers.server.endpoints.all")
local connect = require("rest.http.routers.server.endpoints.connect")
local auth = require("rest.http.routers.server.endpoints.auth")
local liders = require("rest.http.routers.server.endpoints.liders")

local server = function (app)
    local group = app:group("/server")
    group:get("/all", all)
    group:get("/connect", connect)
    group:get("/auth/:code", auth)
    group:get("/liders", liders)
end

return server