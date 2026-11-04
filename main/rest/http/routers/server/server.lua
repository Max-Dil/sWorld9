-- main/rest/http/routers/server/server.lua
local all = require("rest.http.routers.server.endpoints.all")

local server = function (app)
    local group = app:group("/server")
    group:get("/all", all)
end

return server
