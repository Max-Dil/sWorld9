-- main/rest/http/routers/admin/admin.lua
local server_all = require("rest.http.routers.server.endpoints.all")
local server_create = require("rest.http.routers.server.endpoints.create")
local server_update = require("rest.http.routers.server.endpoints.update")
local server_remove = require("rest.http.routers.server.endpoints.remove")

local admin = function (app)
    local group = app:group("/admin")
    local servers = group:group("/servers")

    servers:get("", server_all)
    servers:get("/", server_all)
    servers:post("", server_create)
    servers:post("/", server_create)
    servers:put("/:id", server_update)
    servers:delete("/:id", server_remove)
end

return admin
