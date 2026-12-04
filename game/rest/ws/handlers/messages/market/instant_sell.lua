-- game/rest/ws/handlers/messages/market/instant_sell.lua
local logs = require("luhtp.logs")
local market_instant_sell = require("services.market.instant_sell")

local instant_sell = function (result, data, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/market/instant_sell.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local amounts = {
        wood = data.wood,
        stone = data.stone,
        iron = data.iron,
        gold = data.gold
    }

    for resource_name, value in pairs(amounts) do
        if type(value) ~= "number" or value % 1 ~= 0 or value < 0 or value > 1000000000 then
            logs:write("warning", string.format(
                "[rest/ws/handlers/messages/market/instant_sell.lua] Некорректное количество ресурса. user_id: %d, ресурс: %s, значение: %s",
                    user_id, resource_name, tostring(value)))
            result.error = "market.amount_invalid"
            return
        end
    end

    local earned, err = market_instant_sell(user_id, amounts)

    if not earned then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/market/instant_sell.lua] Мгновенная продажа не выполнена. user_id: %d, код: %s",
                user_id, tostring(err)))
        result.error = err or "market.instant_failed"
        return
    end

    result.data = earned

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/market/instant_sell.lua] Мгновенная продажа выполнена. user_id: %d, заработок: %d",
            user_id, earned))
end

return instant_sell