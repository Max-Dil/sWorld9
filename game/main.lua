-- game/main.lua
math.randomseed(os.time())

local luhtp = require("luhtp.init")
local doenv = require("libs.env")
local logs = require("luhtp.logs")

doenv("deploy/.env")

local http_server = require("rest.http.server")
local sqlite = require("db.sqlite.sqlite")
local tasks = require("tasks.tasks")

local shutdown = function (success, err)
    if success then
        print("Server shutdown")

        tasks:close()
        http_server:close()
        sqlite:close()
        luhtp:close()

        os.exit()
    else
        logs:write("error",
            string.format("[game/main.lua] server shutdown error: %s",
                err))
        print("Server shutdown error", err)
    end
end

luhtp.signal.register("INT",  shutdown)
luhtp.signal.register("TERM", shutdown)
luhtp.signal.register("QUIT", shutdown)

luhtp.spawn(function ()
    print("start sqlite db")
    sqlite:init()

    print("start http server")
    http_server:init()

    print("start tasks")
    tasks:init()
end)