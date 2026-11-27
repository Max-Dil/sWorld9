-- game/services/bots/config.lua
local config = require("libs.config")
local delay = require("services.grid.delay")

local get_number = function (key, default, min, max)
    local value = config.get_number(key)

    if not value or value % 1 ~= 0 or (min and value < min) or (max and value > max) then
        return default
    end

    return value
end

local max_bots = function ()
    return get_number("BOTS_MAX", 20, 1, 500)
end

local id_base = function ()
    return get_number("BOTS_ID_BASE", 1000000000, 1000, 9000000000000000)
end

local radius = function ()
    return get_number("BOTS_RADIUS", 5, 1, 20)
end

local max_cells = function ()
    return get_number("BOTS_MAX_CELLS", 600, 50, 5000)
end

local max_actions = function ()
    return get_number("BOTS_MAX_ACTIONS", 30, 1, 100)
end

local max_players = function ()
    return get_number("BOTS_MAX_PLAYERS", 300, 10, 2000)
end

local max_clans = function ()
    return get_number("BOTS_MAX_CLANS", 30, 1, 200)
end

local interval_seconds = function ()
    return delay.seconds()
end

local exports = {}

exports.max_bots = max_bots
exports.id_base = id_base
exports.radius = radius
exports.max_cells = max_cells
exports.max_actions = max_actions
exports.max_players = max_players
exports.max_clans = max_clans
exports.interval_seconds = interval_seconds

return exports