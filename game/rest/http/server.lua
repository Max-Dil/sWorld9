-- game/rest/http/server.lua
local luhtp = require("luhtp.init")
local conf_load = require("conf.load")

local init = function (self)
    local app = luhtp.server:new()

    local http_conf = conf_load("http")

    if http_conf.cors then -- cors для тестирования
        local cors = require("luhtp.cors")
        app:use(cors({
            origins = {"http://127.0.0.1", "http://127.0.0.1:5500"},
            credentials = true
        }))
    end

    app:get("/", function (_, res, _)
        res:send("sWorld/game")
    end)

    app:get("/health", function (_, res, _)
        res:json({ status = "ok" })
    end)

    app:listen(http_conf.host, http_conf.port)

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