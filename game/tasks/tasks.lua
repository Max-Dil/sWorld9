-- game/tasks/tasks.lua
local logs = require("luhtp.logs")
local unit_unlocks = require("tasks.works.unit_unlocks")
local build_unlocks = require("tasks.works.build_unlocks")

local init = function (self)
    self.unit_unlocks = unit_unlocks
    self.unit_unlocks:init()

    self.build_unlocks = build_unlocks
    self.build_unlocks:init()

    logs:write("info",
        "[tasks/tasks.lua] Задачи запущены: unit_unlocks, build_unlocks")
end

local close = function (self)
    if self.unit_unlocks then
        self.unit_unlocks:close()
    end

    if self.build_unlocks then
        self.build_unlocks:close()
    end

    logs:write("info",
        "[tasks/tasks.lua] Задачи остановлены: unit_unlocks, build_unlocks")
end

local exports = {}

exports.init = init
exports.close = close

return exports
