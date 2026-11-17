-- game/services/stats/wealth.lua
local resource_price = require("states.resource.price")
local resource_type_id = require("states.resource.type_id")

local wealth = function (money, wood, stone, iron, gold)
    local money_p = resource_price[resource_type_id.money] or 1
    local wood_p = resource_price[resource_type_id.wood] or 1
    local stone_p = resource_price[resource_type_id.stone] or 1.5
    local iron_p = resource_price[resource_type_id.iron] or 2.5
    local gold_p = resource_price[resource_type_id.gold] or 5

    return math.floor(
        (money or 0) * money_p
        + (wood or 0) * wood_p
        + (stone or 0) * stone_p
        + (iron or 0) * iron_p
        + (gold or 0) * gold_p)
end

return wealth