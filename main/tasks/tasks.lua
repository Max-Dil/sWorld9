-- main/tasks/tasks.lua
local logs = require("luhtp.logs")
local cleanup_inactive = require("tasks.workers.cleanup_inactive")
local cleanup_logs = require("tasks.workers.cleanup_logs")
local premium_expire = require("tasks.workers.premium_expire")

local init = function (self)
    self.cleanup_inactive = cleanup_inactive
    self.cleanup_inactive:init()

    self.cleanup_logs = cleanup_logs
    self.cleanup_logs:init()

    self.premium_expire = premium_expire
    self.premium_expire:init()

    logs:write("info",
        "[tasks/tasks.lua] Задачи запущены: cleanup_inactive, cleanup_logs, premium_expire")
end

local close = function (self)
    if self.cleanup_inactive then
        self.cleanup_inactive:close()
    end

    if self.cleanup_logs then
        self.cleanup_logs:close()
    end

    if self.premium_expire then
        self.premium_expire:close()
    end

    logs:write("info",
        "[tasks/tasks.lua] Задачи остановлены: cleanup_inactive, cleanup_logs, premium_expire")
end

local exports = {}

exports.init = init
exports.close = close

return exports