-- game/services/bots/modules/trade.lua
local exports = {}

exports.id = "trade"
exports.title = "admin.bots.module.trade"
exports.desc = "admin.bots.module.trade.desc"

exports.prompt = [[# TRADING: Besides instant selling you can trade resources with other players through market lots. Sell surplus above your needs and buy resources you lack when the price is below the state price.]]

exports.tools = {
    {
        id = "sell",
        title = "admin.bots.tool.trade.sell",
        default = true,
        actions = { "sell_market" },
        prompt = [[{"act":"market_sell","resource":"wood","amount":10,"price":2} (list a resource on the player market, price is per unit, free to list, 20% commission on sale)]]
    },
    {
        id = "buy",
        title = "admin.bots.tool.trade.buy",
        default = true,
        actions = { "buy_market" },
        prompt = [[{"act":"buy_market","lot_id":15,"amount":10} (buy from the "offers" lists of the "market" field, costs 1 energy, partial buys allowed)]]
    },
    {
        id = "cancel",
        title = "admin.bots.tool.trade.cancel",
        default = true,
        actions = { "cancel_lot" },
        prompt = [[{"act":"cancel_lot","lot_id":15} (cancel one of your own listings from "my_lots")]]
    }
}

return exports