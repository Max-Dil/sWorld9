-- main/rest/http/routers/admin/admin.lua
local server_all = require("rest.http.routers.server.endpoints.all")
local server_create = require("rest.http.routers.server.endpoints.create")
local server_update = require("rest.http.routers.server.endpoints.update")
local server_remove = require("rest.http.routers.server.endpoints.remove")
local users_list = require("rest.http.routers.admin.endpoints.users_list")
local users_update = require("rest.http.routers.admin.endpoints.users_update")
local users_remove = require("rest.http.routers.admin.endpoints.users_remove")
local users_session = require("rest.http.routers.admin.endpoints.users_session")
local users_session_end = require("rest.http.routers.admin.endpoints.users_session_end")

local admin = function (app)
    local group = app:group("/admin")

    local servers = group:group("/servers")
    servers:get("", server_all)
    servers:get("/", server_all)
    servers:post("", server_create)
    servers:post("/", server_create)
    servers:put("/:id", server_update)
    servers:delete("/:id", server_remove)

    local users = group:group("/users")
    users:get("", users_list)
    users:get("/", users_list)
    users:put("/:id", users_update)
    users:delete("/:id", users_remove)
    users:get("/:id/session", users_session)
    users:delete("/:id/session", users_session_end)
end

return admin
