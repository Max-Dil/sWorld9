-- main/main.lua
math.randomseed(os.time())

local luhtp = require("luhtp.init")
local doenv = require("libs.env")
local logs = require("luhtp.logs")

doenv("deploy/.env")

local http_server = require("rest.http.server")

local shutdown = function (success, err)
    if success then
        print("Server shutdown")

        http_server:close()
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

http_server:init()