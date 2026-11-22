-- game/rest/ws/handlers/messages/clans/withdraw.lua
local logs = require("luhtp.logs")
local clans_withdraw = require("services.clans.withdraw")

local withdraw = function (result, data, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/withdraw.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local res, err = clans_withdraw(user_id, data.clan_id, data.amount)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/clans/withdraw.lua] Вывод не выполнен. user_id: %d, clan_id: %s, amount: %s, код: %s",
                user_id, tostring(data.clan_id), tostring(data.amount), tostring(err)))
        result.error = err or "clans.withdraw_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/clans/withdraw.lua] Вклад выведен. user_id: %d, clan_id: %s",
            user_id, tostring(data.clan_id)))
end

return withdraw