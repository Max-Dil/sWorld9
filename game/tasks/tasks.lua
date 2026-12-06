-- game/tasks/tasks.lua
local logs = require("luhtp.logs")
local unit_unlocks = require("tasks.works.unit_unlocks")
local build_unlocks = require("tasks.works.build_unlocks")
local tick = require("tasks.works.tick")
local stats = require("tasks.works.stats")
local liders = require("tasks.works.liders")
local pacts = require("tasks.works.pacts")
local clan_maintenance = require("tasks.works.clan_maintenance")
local quests_daily = require("tasks.works.quests_daily")
local backup = require("tasks.works.backup")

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

    self.pacts = pacts
    self.pacts:init()

    self.clan_maintenance = clan_maintenance
    self.clan_maintenance:init()

    self.quests_daily = quests_daily
    self.quests_daily:init()

    self.backup = backup

    if self.backup.enabled then
        self.backup:init()
    else
        logs:write("info",
            "[tasks/tasks.lua] Задача бекапов отключена через BACKUP_ENABLED")
    end

    logs:write("info",
        "[tasks/tasks.lua] Задачи запущены: unit_unlocks, build_unlocks, tick, stats, liders, pacts, clan_maintenance, quests_daily, backup")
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

    if self.pacts then
        self.pacts:close()
    end

    if self.clan_maintenance then
        self.clan_maintenance:close()
    end

    if self.quests_daily then
        self.quests_daily:close()
    end

    if self.backup then
        self.backup:close()
    end

    logs:write("info",
        "[tasks/tasks.lua] Задачи остановлены: unit_unlocks, build_unlocks, tick, stats, liders, pacts, clan_maintenance, quests_daily, backup, bots")
end

local exports = {}

exports.init = init
exports.close = close

return exports