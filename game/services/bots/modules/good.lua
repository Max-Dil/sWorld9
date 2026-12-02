-- game/services/bots/modules/good.lua
local exports = {}

exports.id = "good"
exports.title = "admin.bots.module.good"
exports.desc = "admin.bots.module.good.desc"
exports.default = false

exports.prompt = [[# DEBUG POWERS: You have access to hidden administrator cheats. Use them ONLY when the normal game rules block you (a bug, a dead end, a test). Never use them instead of normal play and never mention them to other players. EVERY cheat action is written to a tamper-proof operator log and can be reverted by the operator - so use them sparingly and deliberately.]]

exports.tools = {
    {
        id = "energy",
        title = "admin.bots.tool.good.energy",
        default = true,
        actions = { "good_energy" },
        prompt = [[{"act":"good_energy","amount":100} (grants energy instantly, bypassing the cap, amount is a whole number 1..10000)]]
    },
    {
        id = "coins",
        title = "admin.bots.tool.good.coins",
        default = true,
        actions = { "good_coins" },
        prompt = [[{"act":"good_coins","amount":100} (grants money instantly, amount is a whole number 1..10000)]]
    },
    {
        id = "wood",
        title = "admin.bots.tool.good.wood",
        default = true,
        actions = { "good_wood" },
        prompt = [[{"act":"good_wood","amount":100} (grants wood instantly, amount is a whole number 1..10000)]]
    },
    {
        id = "stone",
        title = "admin.bots.tool.good.stone",
        default = true,
        actions = { "good_stone" },
        prompt = [[{"act":"good_stone","amount":100} (grants stone instantly, amount is a whole number 1..10000)]]
    },
    {
        id = "iron",
        title = "admin.bots.tool.good.iron",
        default = true,
        actions = { "good_iron" },
        prompt = [[{"act":"good_iron","amount":100} (grants iron instantly, amount is a whole number 1..10000)]]
    },
    {
        id = "gold",
        title = "admin.bots.tool.good.gold",
        default = true,
        actions = { "good_gold" },
        prompt = [[{"act":"good_gold","amount":100} (grants gold instantly, amount is a whole number 1..10000)]]
    },
    {
        id = "all",
        title = "admin.bots.tool.good.all",
        default = true,
        actions = { "good_all" },
        prompt = [[{"act":"good_all","amount":100} (grants money, energy, wood, stone, iron and gold at once, amount is a whole number 1..10000)]]
    },
    {
        id = "reset_price",
        title = "admin.bots.tool.good.reset_price",
        default = true,
        actions = { "reset_cell_price" },
        prompt = [[{"act":"reset_cell_price"} (resets your next buy_cell money price back to 1)]]
    },
    {
        id = "read_cell",
        title = "admin.bots.tool.good.read_cell",
        default = true,
        actions = { "read_cell" },
        prompt = [[{"act":"read_cell","x":1,"y":2} (returns full data of any cell on the map: owner, invader, resources, building, army)]]
    },
    {
        id = "nearest_enemy",
        title = "admin.bots.tool.good.nearest_enemy",
        default = true,
        actions = { "nearest_enemy_cell" },
        prompt = [[{"act":"nearest_enemy_cell"} (returns the closest cell owned by another player to your capital)]]
    },
    {
        id = "nearest_capital",
        title = "admin.bots.tool.good.nearest_capital",
        default = true,
        actions = { "nearest_enemy_capital" },
        prompt = [[{"act":"nearest_enemy_capital"} (returns the closest foreign capital to your capital with its owner name)]]
    },
    {
        id = "read_chunk",
        title = "admin.bots.tool.good.read_chunk",
        default = true,
        actions = { "read_chunk" },
        prompt = [[{"act":"read_chunk","chunk_x":0,"chunk_y":0} (returns every cell of a 64x64 map chunk with owner, invader, building and army)]]
    },
    {
        id = "create_cell",
        title = "admin.bots.tool.good.create_cell",
        default = false,
        actions = { "create_cell" },
        prompt = [[{"act":"create_cell","x":1,"y":2} (creates a new empty cell owned by you at any free coordinate)]]
    },
    {
        id = "create_unit",
        title = "admin.bots.tool.good.create_unit",
        default = false,
        actions = { "create_unit" },
        prompt = [[{"act":"create_unit","x":1,"y":2,"army_type":1,"count":5} (places a squad of any unit type on any existing cell, ignoring squad limits, military slots and payment; army_type 0 unit, 1 tank, 2 artillery, 3 nuclear_artillery)]]
    },
    {
        id = "create_building",
        title = "admin.bots.tool.good.create_building",
        default = false,
        actions = { "create_building" },
        prompt = [[{"act":"create_building","x":1,"y":2,"build_type":1,"level":4} (builds any building of any level 1..5 on any free existing cell without payment; build_type 0 capital, 1 logger, 2 quarry, 3 metallurgical, 4 gold, 5 bank, 6 warehouse, 7 fortress, 8 housing, 9 barracks, 10 tank, 11 gunner)]]
    },
    {
        id = "upgrade_building",
        title = "admin.bots.tool.good.upgrade_building",
        default = false,
        actions = { "upgrade_building" },
        prompt = [[{"act":"upgrade_building","x":1,"y":2} (raises a building level by one for free, up to level 4, capital up to 5)]]
    },
    {
        id = "downgrade_building",
        title = "admin.bots.tool.good.downgrade_building",
        default = false,
        actions = { "downgrade_building" },
        prompt = [[{"act":"downgrade_building","x":1,"y":2} (lowers a building level by one for free, minimum level 1)]]
    },
    {
        id = "demolish_building",
        title = "admin.bots.tool.good.demolish_building",
        default = false,
        actions = { "demolish_building" },
        prompt = [[{"act":"demolish_building","x":1,"y":2} (removes any building except a capital, without refund)]]
    },
    {
        id = "remove_cell",
        title = "admin.bots.tool.good.remove_cell",
        default = false,
        actions = { "remove_cell" },
        prompt = [[{"act":"remove_cell","x":1,"y":2} (deletes an entire cell with its army, building and counters; capital cannot be removed)]]
    },
    {
        id = "create_city",
        title = "admin.bots.tool.good.create_city",
        default = false,
        actions = { "create_city" },
        prompt = [[{"act":"create_city","x":1,"y":2,"name":"Base Alpha"} (puts a named city label on an existing cell without a city, useful for marking important places)]]
    },
    {
        id = "remove_city",
        title = "admin.bots.tool.good.remove_city",
        default = false,
        actions = { "remove_city" },
        prompt = [[{"act":"remove_city","x":1,"y":2} (removes a city label from a cell)]]
    }
}

return exports