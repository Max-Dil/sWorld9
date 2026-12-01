-- game/services/bots/modules/market.lua
local exports = {}

exports.id = "market"
exports.title = "admin.bots.module.market"
exports.desc = "admin.bots.module.market.desc"

exports.prompt = [[# MARKET: The player market lets players trade resources with each other. Every listing costs a 20% seller commission, buying costs 1 energy, partial buys are allowed.]]

exports.tools = {
    {
        id = "prices",
        title = "admin.bots.tool.market.prices",
        default = true,
        prompt = [[The situation JSON field "market" shows for each resource (wood, stone, iron, gold) the average, minimum and maximum price, the total volume on sale and "offers" - the cheapest open lots of OTHER players as {"lot_id":N,"price":N,"amount":N}. Your own listings are in "my_lots" and can never be bought by you. State instant_sell prices are wood 1, stone 1.5, iron 2.5, gold 5.]]
    }
}

return exports