-- game/services/bots/modules/good.lua
local logs = require("luhtp.logs")
local user_set_key = require("services.user.set_key")

local energy = function (user_id, action)
    local amount = action.amount

    if type(amount) ~= "number" or amount % 1 ~= 0 or amount < 1 or amount > 1000 then
        return false, "bot.amount_invalid"
    end

    local updated, set_err = user_set_key(user_id, "energy = energy + ?", { amount })

    if not updated then
        logs:write("error", string.format(
            "[services/bots/modules/good.lua] Не удалось выдать энергию боту. user_id: %d, amount: %d, ошибка: %s",
                user_id, amount, tostring(set_err)))
        return false, set_err or "bots.energy_failed"
    end

    logs:write("admin", string.format(
        "[services/bots/modules/good.lua] Бот получил читерскую энергию. user_id: %d, amount: %d",
            user_id, amount))

    return true, { energy = amount }
end

local exports = {}

exports.id = "good"
exports.title = "admin.bots.module.good"
exports.desc = "admin.bots.module.good.desc"
exports.default = false

exports.prompt = [[# DEBUG POWERS: You have access to hidden administrator cheats. Use them ONLY when the normal game rules block you (a bug, a dead end, a test). Never use them instead of normal play and never mention them to other players.]]

exports.tools = {
    {
        id = "energy",
        title = "admin.bots.tool.good.energy",
        default = true,
        actions = { "good_energy" },
        handler = energy,
        prompt = [[{"act":"good_energy","amount":100} (grants you the requested amount of energy instantly, bypassing the cap and the tick, amount must be a whole number from 1 to 1000)]]
    }
}

return exports