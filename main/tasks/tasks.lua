-- main/tasks/tasks.lua
local logs = require("luhtp.logs")
local cleanup_inactive = require("tasks.workers.cleanup_inactive")

local init = function (self)
    self.cleanup_inactive = cleanup_inactive
    self.cleanup_inactive:init()

    logs:write("info",
        "[tasks/tasks.lua] Задачи запущены: cleanup_inactive")
end

local close = function (self)
    if self.cleanup_inactive then
        self.cleanup_inactive:close()
    end

    logs:write("info",
        "[tasks/tasks.lua] Задачи остановлены: cleanup_inactive")
end

local exports = {}

exports.init = init
exports.close = close

return exports