-- game/services/bots/context/load_market.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local bots_context_constants = require("services.bots.context.constants")

local load_market = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/context/load_market.lua] Некорректный id игрока. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "bots.user_id_invalid"
    end

    local stats = {}

    local stmt, err = sqlite:prepare([[
        SELECT resource_id, AVG(price) AS avg_price, MIN(price) AS min_price,
            MAX(price) AS max_price, COUNT(*) AS lots, SUM(amount) AS total
        FROM market_lots
        WHERE amount > 0
        GROUP BY resource_id
    ]])

    if stmt then
        for row in stmt:nrows() do
            local rid = row.resource_id

            if type(rid) == "number" and rid >= 0 and rid <= 3 then
                stats[rid] = {
                    avg = math.floor((row.avg_price or 0) * 100 + 0.5) / 100,
                    min = row.min_price,
                    max = row.max_price,
                    lots = row.lots,
                    total = row.total,
                    offers = {}
                }
            end
        end
    else
        logs:write("error",
            string.format("[services/bots/context/load_market.lua] Не удалось подготовить запрос статистики рынка. Ошибка: %s",
                tostring(err or sqlite:errmsg())))
    end

    local offers_stmt, offers_err = sqlite:prepare([[
        SELECT id, resource_id, price, amount
        FROM market_lots
        WHERE amount > 0 AND seller_id != ?
        ORDER BY resource_id ASC, price ASC, id ASC
        LIMIT 240
    ]])

    if offers_stmt then
        offers_stmt:bind_values(user_id)

        for row in offers_stmt:nrows() do
            local rid = row.resource_id

            if type(rid) == "number" and rid >= 0 and rid <= 3 then
                local stat = stats[rid]

                if stat and #stat.offers < 6 then
                    stat.offers[#stat.offers + 1] = {
                        lot_id = row.id,
                        price = row.price,
                        amount = row.amount
                    }
                end
            end
        end
    else
        logs:write("error",
            string.format("[services/bots/context/load_market.lua] Не удалось подготовить запрос офферов рынка. User_ID: %d, Ошибка: %s",
                user_id, tostring(offers_err or sqlite:errmsg())))
    end

    local market = {}
    local resource_names = bots_context_constants.resource_names

    for rid = 0, 3 do
        if stats[rid] then
            market[resource_names[rid]] = stats[rid]
        end
    end

    local my_lots_stmt, my_err = sqlite:prepare([[
        SELECT id, resource_id, price, amount
        FROM market_lots
        WHERE seller_id = ? AND amount > 0
        ORDER BY id ASC
        LIMIT 50
    ]])

    local my_lots = {}

    if my_lots_stmt then
        my_lots_stmt:bind_values(user_id)

        for row in my_lots_stmt:nrows() do
            local rid = row.resource_id

            if type(rid) == "number" and rid >= 0 and rid <= 3 then
                my_lots[#my_lots + 1] = {
                    lot_id = row.id,
                    resource = resource_names[rid] or tostring(rid),
                    price = row.price,
                    amount = row.amount
                }
            end
        end
    else
        logs:write("error",
            string.format("[services/bots/context/load_market.lua] Не удалось подготовить запрос своих лотов. User_ID: %d, Ошибка: %s",
                user_id, tostring(my_err or sqlite:errmsg())))
    end

    return {
        market = market,
        my_lots = my_lots
    }
end

return load_market