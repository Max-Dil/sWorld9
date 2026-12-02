-- game/services/bots/context/constants.lua
return {
    build_short = {
        [0] = "capital",
        [1] = "logger",
        [2] = "quarry",
        [3] = "metallurgical",
        [4] = "gold",
        [5] = "bank",
        [6] = "warehouse",
        [7] = "fortress",
        [8] = "housing",
        [9] = "barracks",
        [10] = "tank",
        [11] = "gunner"
    },
    unit_short = {
        [0] = "unit",
        [1] = "tank",
        [2] = "artillery",
        [3] = "nuclear_artillery"
    },
    resource_names = {
        [0] = "wood",
        [1] = "stone",
        [2] = "iron",
        [3] = "gold"
    },
    state_prices = {
        wood = 1,
        stone = 1.5,
        iron = 2.5,
        gold = 5
    },
    resolve_chunk_size = 90
}