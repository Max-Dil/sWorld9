-- game/rest/ws/handlers/messages/grid/build/price.lua
local logs = require("luhtp.logs")
local grid_get_key = require("services.grid.get_key")
local build_get = require("services.grid.build.get")
local build_price = require("services.grid.build.price")
local build_price_config = require("states.build.price")
local resource_id_type = require("states.resource.id_type")
local user_get_key = require("services.user.get_key")

local REFUND_PERCENT = 0.1

local price = function (result, data, ws)
    local user_id = ws.user_id
    local x, y = data.x, data.y

    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/price.lua] Некорректная позиция x. user_id: %s, X: %s, тип: %s",
                tostring(user_id), tostring(x), type(x)))
        result.error = "common.x_invalid"
        return
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/price.lua] Некорректная позиция y. user_id: %s, Y: %s, тип: %s",
                tostring(user_id), tostring(y), type(y)))
        result.error = "common.y_invalid"
        return
    end

    local row, row_err = grid_get_key(x, y, "user_id", true)

    if not row then
        local message = row_err or "grid.cell_not_found"
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/price.lua] Клетка не найдена. user_id: %s, X: %s, Y: %s, ошибка: %s",
                tostring(user_id), tostring(x), tostring(y), tostring(row_err)))
        result.error = message
        return
    end

    if row[1] ~= user_id then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/price.lua] Клетка не принадлежит игроку. user_id: %s, владелец: %s, X: %d, Y: %d",
                tostring(user_id), tostring(row[1]), x, y))
        result.error = "grid.cell_not_own"
        return
    end

    local build_data, build_err = build_get(x, y)

    if not build_data then
        local message = build_err or "build.not_found"
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/price.lua] Здание не найдено. user_id: %s, X: %d, Y: %d, ошибка: %s",
                tostring(user_id), x, y, tostring(build_err)))
        result.error = message
        return
    end

    local build_type = build_data.build_type
    local build_level = build_data.build_level
    local next_level = build_level + 1

    local next_price, multiplier = build_price(user_id, build_type, next_level)

    if not next_price then
        local message = multiplier == "build.price_level_missing" and "build.max_level" or (multiplier or "build.price_type_missing")
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/price.lua] Ошибка получения цены улучшения. user_id: %d, X: %d, Y: %d, build_type: %d, build_level: %d, ошибка: %s",
                user_id, x, y, build_type, build_level, tostring(multiplier)))
        result.error = message
        return
    end

    local upgrade_price = {}
    for resource_id, amount in pairs(next_price) do
        local name = resource_id_type[resource_id]
        if name and amount > 0 then
            upgrade_price[name] = amount
        end
    end

    local demolish_refund = {}
    local type_price = build_price_config[build_type]
    local level_price = type_price and type_price[build_level]

    if type(level_price) == "table" then
        for resource_id, base in pairs(level_price) do
            local name = resource_id_type[resource_id]
            local amount = math.floor((tonumber(base) or 0) * REFUND_PERCENT)
            if name and amount > 0 then
                demolish_refund[name] = amount
            end
        end
    end

    local have_row, have_err = user_get_key(user_id, "wood, stone, iron, gold, money", true)

    if not have_row then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/price.lua] Ошибка получения ресурсов игрока. user_id: %d, ошибка: %s",
                user_id, tostring(have_err)))
        result.error = have_err or "common.player_not_found"
        return
    end

    logs:write("info",
        string.format("[rest/ws/handlers/messages/grid/build/price.lua] Цена улучшения получена. user_id: %d, X: %d, Y: %d, build_type: %d, build_level: %d, next_level: %d, множитель: %s",
            user_id, x, y, build_type, build_level, next_level, tostring(multiplier)))

    result.data = {
        x = x,
        y = y,
        build_type = build_type,
        build_level = build_level,
        next_level = next_level,
        price = upgrade_price,
        refund = demolish_refund,
        have = {
            wood = have_row[1],
            stone = have_row[2],
            iron = have_row[3],
            gold = have_row[4],
            money = have_row[5]
        }
    }
end

return price