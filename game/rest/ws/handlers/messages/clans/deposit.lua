-- game/rest/ws/handlers/messages/clans/deposit.lua
local logs = require("luhtp.logs")
local clans_deposit = require("services.clans.deposit")

local deposit = function (result, data, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/deposit.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local amount = data.amount

    if type(amount) ~= "number" or amount % 1 ~= 0 or amount < 1 or amount > 1000000000 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/deposit.lua] Некорректная сумма вклада. user_id: %d, amount: %s",
                user_id, tostring(amount)))
        result.error = "clans.amount_invalid"
        return
    end

    local res, err = clans_deposit(user_id, amount)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/clans/deposit.lua] Вклад не внесён. user_id: %d, amount: %s, код: %s",
                user_id, tostring(data.amount), tostring(err)))
        result.error = err or "clans.deposit_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/clans/deposit.lua] Вклад внесён. user_id: %d, amount: %d",
            user_id, amount))
end

return deposit