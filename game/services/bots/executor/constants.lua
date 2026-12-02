-- game/services/bots/executor/constants.lua
return {
    build_names = {
        logger = 1,
        quarry = 2,
        metallurgical = 3,
        gold = 4,
        bank = 5,
        warehouse = 6,
        fortress = 7,
        housing = 8,
        barracks = 9,
        tank = 10,
        gunner = 11
    },
    build_aliases = {
        mine = "metallurgical",
        gold_mine = "gold",
        house = "housing",
        tank_factory = "tank",
        artillery_factory = "gunner"
    },
    unit_names = {
        unit = 0,
        tank = 1,
        artillery = 2,
        nuclear_artillery = 3
    },
    unit_aliases = {
        infantry = "unit",
        nuclear = "nuclear_artillery"
    },
    act_aliases = {
        instant_sell = "sell_state",
        sell_instant = "sell_state",
        market_sell = "sell_market",
        market_buy = "buy_market",
        unit_buy = "hire",
        buy_unit = "hire",
        hire_units = "hire",
        global_chat = "chat",
        public_chat = "chat",
        chat_global = "chat",
        private_chat = "mail",
        chat_private = "mail",
        direct = "mail",
        direct_chat = "mail",
        chat_clan = "clan_chat"
    },
    resource_names = {
        wood = true,
        stone = true,
        iron = true,
        gold = true
    },
    core_actions = {
        build = true,
        upgrade = true,
        upgrade_all = true,
        demolish = true,
        hire = true,
        move = true,
        attack = true,
        split = true,
        buy_cell = true,
        revolt = true,
        claim_quest = true
    }
}