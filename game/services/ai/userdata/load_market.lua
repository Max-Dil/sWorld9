-- game/services/ai/userdata/load_market.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local states_resource_id_type = require("states.resource.id_type")

local load_market = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/userdata/load_market.lua] Некорректный id игрока. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "ai.userdata_failed"
    end

    local stmt, err = sqlite:prepare([[
        SELECT resource_id, price, amount
        FROM market_lots
        WHERE seller_id = ?
        ORDER BY resource_id ASC, price ASC
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/ai/userdata/load_market.lua] Не удалось подготовить запрос лотов рынка. User_ID: %d, Ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "ai.userdata_failed"
    end

    stmt:bind_values(user_id)

    local lots = {}
    local count = 0

    while true do
        local res = stmt:step()
        if res == sqlite.DONE then
            break
        end

        if res ~= sqlite.ROW then
            logs:write("error",
                string.format("[services/ai/userdata/load_market.lua] Ошибка чтения лотов рынка. User_ID: %d, Код: %s, Ошибка: %s",
                    user_id, tostring(res), tostring(sqlite:errmsg())))
            return nil, "ai.userdata_failed"
        end

        local resource_id = stmt:get_value(0)
        local price = stmt:get_value(1)
        local amount = stmt:get_value(2)
        local resource = states_resource_id_type[resource_id]

        if type(price) == "number" and type(amount) == "number" and type(resource) == "string" then
            count = count + 1
            lots[count] = {
                resource = resource,
                price = price,
                amount = amount
            }
        else
            logs:write("warning",
                string.format("[services/ai/userdata/load_market.lua] Некорректный лот рынка. User_ID: %d",
                    user_id))
        end
    end

    return lots
end

return load_market