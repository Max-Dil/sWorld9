-- game/tasks/tasks.lua
local logs = require("luhtp.logs")
local unit_unlocks = require("tasks.works.unit_unlocks")
local build_unlocks = require("tasks.works.build_unlocks")
local tick = require("tasks.works.tick")
local stats = require("tasks.works.stats")
local liders = require("tasks.works.liders")

local init = function (self)
    self.unit_unlocks = unit_unlocks
    self.unit_unlocks:init()

    self.build_unlocks = build_unlocks
    self.build_unlocks:init()

    self.tick = tick
    self.tick:init()

    self.stats = stats
    self.stats:init()

    self.liders = liders
    self.liders:init()

    logs:write("info",
        "[tasks/tasks.lua] Задачи запущены: unit_unlocks, build_unlocks, tick, stats, liders")
end

local close = function (self)
    if self.unit_unlocks then
        self.unit_unlocks:close()
    end

    if self.build_unlocks then
        self.build_unlocks:close()
    end

    if self.tick then
        self.tick:close()
    end

    if self.stats then
        self.stats:close()
    end

    if self.liders then
        self.liders:close()
    end

    logs:write("info",
        "[tasks/tasks.lua] Задачи остановлены: unit_unlocks, build_unlocks, tick, stats, liders")
end

local exports = {}

exports.init = init
exports.close = close

return exports
