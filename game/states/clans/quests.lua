-- states/clans/quests.lua
local exports = {}

exports.order = {
    "damage",
    "destroy_units",
    "build",
    "upgrade",
    "demolish",
    "capture",
    "buy_cells",
    "unit_military",
    "spend_energy",
    "mine",
    "instant_sell",
    "military_build"
}

exports.requirements = {
    damage = 10000,
    destroy_units = 500,
    build = 100,
    upgrade = 50,
    demolish = 50,
    capture = 25,
    buy_cells = 15,
    unit_military = 1000,
    spend_energy = 100,
    mine = 20000,
    instant_sell = 5000,
    military_build = 10
}

exports.rewards = {
    damage = { wood = 30, stone = 20, iron = 10, gold = 0 },
    destroy_units = { wood = 25, stone = 20, iron = 10, gold = 0 },
    build = { wood = 40, stone = 20, iron = 0, gold = 0 },
    upgrade = { wood = 30, stone = 20, iron = 10, gold = 0 },
    demolish = { wood = 30, stone = 20, iron = 0, gold = 0 },
    capture = { wood = 20, stone = 25, iron = 10, gold = 0 },
    buy_cells = { wood = 20, stone = 30, iron = 10, gold = 0 },
    unit_military = { wood = 40, stone = 0, iron = 20, gold = 0 },
    spend_energy = { wood = 20, stone = 20, iron = 0, gold = 0 },
    mine = { wood = 40, stone = 20, iron = 10, gold = 0 },
    instant_sell = { wood = 0, stone = 20, iron = 15, gold = 5 },
    military_build = { wood = 0, stone = 0, iron = 40, gold = 10 }
}

return exports