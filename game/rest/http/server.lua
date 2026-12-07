-- game/rest/http/server.lua
local luhtp = require("luhtp.init")
local config = require("libs.config")
local router_auth = require("rest.http.routers.auth.auth")
local router_game = require("rest.http.routers.game.game")
local router_internal = require("rest.http.routers.internal.internal")
local router_studio = require("rest.http.routers.studio.studio")
local middleware_log = require("rest.middleware.log")
local middleware_admin_static = require("rest.middleware.admin_static")
local middleware_static = require("rest.middleware.static")

local init = function (self)
    local app = luhtp.server:new()

    app:use(middleware_log)

    local http_host = config.get("HTTP_HOST")
    local http_port = config.get_number("HTTP_PORT")
    local http_cors = config.get_bool("HTTP_CORS")

    if http_cors then
        local cors = require("luhtp.cors")
        app:use(cors({
            origins = {"http://127.0.0.1", "http://127.0.0.1:5500", "http://127.0.0.1:5501", "http://127.0.0.1:8080"},
            credentials = true
        }))
    end

    app:use(middleware_admin_static)
    app:use(middleware_static)

    app:get("/health", function (_, res, _)
        res:json({ status = "ok" })
    end)

    router_auth(app)
    router_game(app)
    router_internal(app)
    router_studio(app)

    app:listen(http_host, http_port)

    self.app = app
end

local close = function (self)
    if self.app then
        self.app:close()
        self.app = nil
    end
end

local exports = {}

exports.init = init
exports.close = close

return exports