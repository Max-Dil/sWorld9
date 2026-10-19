-- main/main.lua
math.randomseed(os.time())

local luhtp = require("luhtp.init")
local doenv = require("libs.env")

doenv("deploy/.env")

local shutdown = function (success, err)
    if success then
        print("Server shutdown")

        luhtp:close()

        os.exit()
    else
        print("Server shutdown error", err)
    end
end

luhtp.signal.register("INT",  shutdown)
luhtp.signal.register("TERM", shutdown)
luhtp.signal.register("QUIT", shutdown)