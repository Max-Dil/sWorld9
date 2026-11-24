-- states/quests/defs.lua
local build_type_id = require("states.build.type_id")
local unit_type_id = require("states.unit.type_id")
local resource_type_id = require("states.resource.type_id")

local MAX_LEVEL = 20
local ACTIVE_COUNT = 10
local DAILY_COUNT = 3
local DAILY_MAX_LEVEL = 5
local ENERGY_PER_LEVEL = 1
local DAILY_ENERGY = 2
local ENERGY_LIMIT = 72
local MAX_FACTOR = 512

local order = {
    "build_logger",
    "build_quarry",
    "build_metallurgical",
    "build_gold",
    "build_warehouse",
    "build_bank",
    "build_housing",
    "build_fortress",
    "build_barracks",
    "build_tank",
    "build_gunner",

    "upgrade_logger",
    "upgrade_quarry",
    "upgrade_metallurgical",
    "upgrade_gold",
    "upgrade_warehouse",
    "upgrade_bank",
    "upgrade_housing",
    "upgrade_fortress",
    "upgrade_barracks",
    "upgrade_tank",
    "upgrade_gunner",

    "build_any",
    "upgrade_any",
    "demolish_any",
    "upgrade_capital",

    "recruit_units",
    "split_unit",

    "join_clan",
    "pact_any",
    "pact_1",
    "pact_3",
    "pact_7",

    "destroy_units",
    "destroy_cell",
    "destroy_unit",
    "destroy_tank",
    "destroy_artillery",
    "destroy_nuclear",

    "capture_cells",
    "revolt_cells",

    "instant_sell_wood",
    "instant_sell_stone",
    "instant_sell_iron",
    "instant_sell_gold",
    "instant_sell_any",

    "market_sell_wood",
    "market_sell_stone",
    "market_sell_iron",
    "market_sell_gold",
    "market_sell_any",

    "market_buy_wood",
    "market_buy_stone",
    "market_buy_iron",
    "market_buy_gold",
    "market_buy_any",

    "pixel_graphics",
    "global_chat",
    "private_message",
    "clan_chat",

    "clan_deposit",
    "revolt"
}

local quests = {
    build_logger = { target = 1, once = true },
    build_quarry = { target = 1, once = true },
    build_metallurgical = { target = 1, once = true },
    build_gold = { target = 1, once = true },
    build_warehouse = { target = 1, once = true },
    build_bank = { target = 1, once = true },
    build_housing = { target = 1, once = true },
    build_fortress = { target = 1, once = true },
    build_barracks = { target = 1, once = true },
    build_tank = { target = 1, once = true },
    build_gunner = { target = 1, once = true },

    upgrade_logger = { target = 1, once = true },
    upgrade_quarry = { target = 1, once = true },
    upgrade_metallurgical = { target = 1, once = true },
    upgrade_gold = { target = 1, once = true },
    upgrade_warehouse = { target = 1, once = true },
    upgrade_bank = { target = 1, once = true },
    upgrade_housing = { target = 1, once = true },
    upgrade_fortress = { target = 1, once = true },
    upgrade_barracks = { target = 1, once = true },
    upgrade_tank = { target = 1, once = true },
    upgrade_gunner = { target = 1, once = true },

    build_any = { target = 2, special = { [1] = "unlock_builds" } },
    upgrade_any = { target = 2, special = { [1] = "unlock_builds" } },
    demolish_any = { target = 2 },
    upgrade_capital = { target = 1, special = { [1] = "unlock_builds" } },

    recruit_units = { target = 5, special = { [1] = "unlock_units" } },
    split_unit = { target = 1, once = true, special = { [1] = "unlock_units" } },

    join_clan = { target = 1, once = true, condition = "not_in_clan" },
    pact_any = { target = 1, once = true },
    pact_1 = { target = 1, once = true },
    pact_3 = { target = 1, once = true },
    pact_7 = { target = 1, once = true },

    destroy_units = { target = 5 },
    destroy_cell = { target = 1 },
    destroy_unit = { target = 10 },
    destroy_tank = { target = 5 },
    destroy_artillery = { target = 1 },
    destroy_nuclear = { target = 1 },

    capture_cells = { target = 10 },
    revolt_cells = { target = 5 },

    instant_sell_wood = { target = 100 },
    instant_sell_stone = { target = 100 },
    instant_sell_iron = { target = 100 },
    instant_sell_gold = { target = 100 },
    instant_sell_any = { target = 500 },

    market_sell_wood = { target = 50 },
    market_sell_stone = { target = 50 },
    market_sell_iron = { target = 50 },
    market_sell_gold = { target = 50 },
    market_sell_any = { target = 250 },

    market_buy_wood = { target = 100 },
    market_buy_stone = { target = 100 },
    market_buy_iron = { target = 100 },
    market_buy_gold = { target = 100 },
    market_buy_any = { target = 500 },

    pixel_graphics = { target = 1, once = true },
    global_chat = { target = 1, once = true },
    private_message = { target = 1, once = true },
    clan_chat = { target = 1, once = true, condition = "in_clan" },

    clan_deposit = { target = 1000 },
    revolt = { target = 1, condition = "has_captured" }
}

local build_quest_by_type = {
    [build_type_id.logger] = "build_logger",
    [build_type_id.quarry] = "build_quarry",
    [build_type_id.metallurgical] = "build_metallurgical",
    [build_type_id.gold] = "build_gold",
    [build_type_id.warehouse] = "build_warehouse",
    [build_type_id.bank] = "build_bank",
    [build_type_id.housing] = "build_housing",
    [build_type_id.fortress] = "build_fortress",
    [build_type_id.barracks] = "build_barracks",
    [build_type_id.tank] = "build_tank",
    [build_type_id.gunner] = "build_gunner"
}

local upgrade_quest_by_type = {
    [build_type_id.logger] = "upgrade_logger",
    [build_type_id.quarry] = "upgrade_quarry",
    [build_type_id.metallurgical] = "upgrade_metallurgical",
    [build_type_id.gold] = "upgrade_gold",
    [build_type_id.warehouse] = "upgrade_warehouse",
    [build_type_id.bank] = "upgrade_bank",
    [build_type_id.housing] = "upgrade_housing",
    [build_type_id.fortress] = "upgrade_fortress",
    [build_type_id.barracks] = "upgrade_barracks",
    [build_type_id.tank] = "upgrade_tank",
    [build_type_id.gunner] = "upgrade_gunner"
}

local destroy_quest_by_type = {
    [unit_type_id.unit] = "destroy_unit",
    [unit_type_id.tank] = "destroy_tank",
    [unit_type_id.artillery] = "destroy_artillery",
    [unit_type_id.nuclear_artillery] = "destroy_nuclear"
}

local resource_names = {
    [resource_type_id.wood] = "wood",
    [resource_type_id.stone] = "stone",
    [resource_type_id.iron] = "iron",
    [resource_type_id.gold] = "gold"
}

local reward_tiers = {
    { wood = 10 },
    { wood = 10, stone = 8 },
    { wood = 10, stone = 8, iron = 6 },
    { wood = 10, stone = 8, iron = 6, gold = 4 }
}

local tier_for_level = function (level)
    if level < 5 then
        return 1
    end

    if level < 10 then
        return 2
    end

    if level < 15 then
        return 3
    end

    return 4
end

local factor = function (level)
    if type(level) ~= "number" or level % 1 ~= 0 or level < 1 then
        level = 1
    end

    if level > MAX_LEVEL then
        level = MAX_LEVEL
    end

    local value = 2 ^ (level - 1)

    if value > MAX_FACTOR then
        value = MAX_FACTOR
    end

    return value
end

local target = function (quest_key, level)
    local def = quests[quest_key]

    if not def then
        return 0
    end

    if def.once then
        return 1
    end

    local value = math.floor(def.target * factor(level))

    if value < 1 then
        value = 1
    end

    return value
end

local reward = function (quest_key, level, is_daily)
    local def = quests[quest_key]

    if not def then
        return nil
    end

    local tier = reward_tiers[tier_for_level(level)]
    local multiplier = factor(level)
    local rewards = {
        energy = is_daily and DAILY_ENERGY or ENERGY_PER_LEVEL,
        wood = 0,
        stone = 0,
        iron = 0,
        gold = 0
    }

    for name, base in pairs(tier) do
        rewards[name] = math.floor(base * multiplier)
    end

    return rewards
end

local special_for = function (quest_key, level)
    local def = quests[quest_key]

    if not def or not def.special then
        return nil
    end

    return def.special[level]
end

local exports = {}

exports.order = order
exports.quests = quests
exports.build_quest_by_type = build_quest_by_type
exports.upgrade_quest_by_type = upgrade_quest_by_type
exports.destroy_quest_by_type = destroy_quest_by_type
exports.resource_names = resource_names
exports.reward_tiers = reward_tiers
exports.tier_for_level = tier_for_level
exports.factor = factor
exports.target = target
exports.reward = reward
exports.special_for = special_for
exports.MAX_LEVEL = MAX_LEVEL
exports.ACTIVE_COUNT = ACTIVE_COUNT
exports.DAILY_COUNT = DAILY_COUNT
exports.DAILY_MAX_LEVEL = DAILY_MAX_LEVEL
exports.ENERGY_PER_LEVEL = ENERGY_PER_LEVEL
exports.DAILY_ENERGY = DAILY_ENERGY
exports.ENERGY_LIMIT = ENERGY_LIMIT
exports.MAX_FACTOR = MAX_FACTOR

return exports