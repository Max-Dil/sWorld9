-- game/services/user/defaults.lua
local defaults = {
    creation_cost             = 1.0,

    capital_X                 = nil,
    capital_Y                 = nil,

    money                     = 100,
    limit_money               = 100,
    energy                    = 3,

    wood                      = 0,
    stone                     = 0,
    iron                      = 0,
    gold                      = 0,
    limit_resources           = 100,

    military                  = 0,
    limit_military            = 0,

    count_cells               = 0,
    ideology                  = 1,

    count_unit                = 0,
    count_tank                = 0,
    count_artillery           = 0,
    count_nuclear_artillery   = 0,

    count_build_capital       = 0,
    count_build_logger        = 0,
    count_build_quarry        = 0,
    count_build_metallurgical = 0,
    count_build_gold          = 0,
    count_build_bank          = 0,
    count_build_warehouse     = 0,
    count_build_housing       = 0,
    count_build_fortress      = 0,
    count_build_barracks      = 0,
    count_build_tank          = 0,
    count_build_gunner        = 0,
}

return defaults