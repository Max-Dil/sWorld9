-- game/services/bots/modules/quick_sell.lua
local exports = {}

exports.id = "quick_sell"
exports.title = "admin.bots.module.quick_sell"
exports.desc = "admin.bots.module.quick_sell.desc"

exports.prompt = [[# QUICK SELL: The state buys any resource instantly at fixed prices: wood 1, stone 1.5, iron 2.5, gold 5 money per unit, without commission and without waiting for a buyer.]]

exports.tools = {
    {
        id = "sell",
        title = "admin.bots.tool.quick_sell.sell",
        default = true,
        actions = { "sell_state" },
        prompt = [[{"act":"instant_sell","wood":10,"stone":0,"iron":0,"gold":0} (sell resources to the state instantly at the fixed prices above, costs 1 energy; put 0 or omit resources you keep)]]
    }
}

return exports