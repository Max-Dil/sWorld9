-- main/main.lua
math.randomseed(os.time())

local luhtp = require("luhtp.init")
local doenv = require("libs.env")
local logs = require("luhtp.logs")

doenv("deploy/.env")

local redis = require("db.redis.redis")
local http_server = require("rest.http.server")

local shutdown = function (success, err)
    if success then
        print("Server shutdown")

        http_server:close()
        redis:close()
        luhtp:close()

        os.exit()
    else
        logs:write("error",
            string.format("[main/main.lua] server shutdown error: %s",
                err))
        print("Server shutdown error", err)
    end
end

luhtp.signal.register("INT",  shutdown)
luhtp.signal.register("TERM", shutdown)
luhtp.signal.register("QUIT", shutdown)

luhtp.spawn(function ()
    print("start redis server")
    redis:init()

    print("start http server")
    http_server:init()
end)