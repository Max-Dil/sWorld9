-- main/rest/http/server.lua
local luhtp = require("luhtp.init")
local config = require("libs.config")
local router_auth = require("rest.http.routers.auth.auth")
local router_server = require("rest.http.routers.server.server")
local router_user = require("rest.http.routers.user.user")
local router_admin = require("rest.http.routers.admin.admin")
local router_consent = require("rest.http.routers.consent.consent")
local router_internal = require("rest.http.routers.internal.internal")
local middleware_log = require("rest.middleware.log")
local middleware_authorization = require("rest.middleware.authorization")
local middleware_admin = require("rest.middleware.admin")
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
            origins = {"http://127.0.0.1", "http://127.0.0.1:5500", "http://127.0.0.1:5501", "http://127.0.0.1:8081"},
            headers = {"Content-Type", "Authorization", "X-Requested-With", "X-Captcha-Token", "X-Captcha-Signature"},
            credentials = true
        }))
    end

    app:get("/health", function (_, res, _)
        res:json({ status = "ok" })
    end)

    app:use(middleware_admin_static)
    app:use(middleware_static)
    app:use(middleware_authorization)
    app:use(middleware_admin)

    router_auth(app)
    router_consent(app)
    router_server(app)
    router_user(app)
    router_admin(app)
    router_internal(app)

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