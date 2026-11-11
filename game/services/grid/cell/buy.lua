-- game/services/grid/cell/buy.lua
local logs = require("luhtp.logs")
local cell_check = require("services.grid.cell.check")
local cell_price = require("services.grid.cell.price")
local user_get_key = require("services.user.get_key")
local user_set_key = require("services.user.set_key")
local transaction = require("services.transaction")

local buy = function (user_id, x, y)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/buy.lua] user_id должен быть целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/buy.lua] Позиция x должна быть целым числом. X: %s, тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/buy.lua] Позиция y должна быть целым числом. Y: %s, тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local tx_error
    local ok, err = transaction("services/grid/cell/buy.lua", function()
        local occupied, check_err = cell_check(x, y)
        if occupied == nil then
            tx_error = check_err or "common.execute_failed"
            error(tx_error)
        end
        if occupied then
            logs:write("warning",
                string.format("[services/grid/cell/buy.lua] Клетка уже занята. user_id: %d, X: %d, Y: %d",
                    user_id, x, y))
            tx_error = "grid.cell_exists"
            error(tx_error)
        end

        local current_price, new_price, adjacent = cell_price(user_id, x, y)
        if not current_price then
            tx_error = new_price or "common.execute_failed"
            error(tx_error)
        end
        if adjacent < 1 then
            logs:write("warning",
                string.format("[services/grid/cell/buy.lua] Рядом нет клеток игрока. user_id: %d, X: %d, Y: %d",
                    user_id, x, y))
            tx_error = "grid.cell_not_adjacent"
            error(tx_error)
        end

        local row, get_err = user_get_key(user_id, "money, energy", true)
        if not row then
            tx_error = get_err or "common.player_not_found"
            error(tx_error)
        end

        local money, energy = row[1], row[2]
        if type(money) ~= "number" or type(energy) ~= "number" then
            logs:write("error",
                string.format("[services/grid/cell/buy.lua] Некорректные ресурсы игрока. user_id: %d, money: %s, energy: %s",
                    user_id, tostring(money), tostring(energy)))
            tx_error = "common.execute_failed"
            error(tx_error)
        end
        if money < current_price or energy < 2 then
            logs:write("warning",
                string.format("[services/grid/cell/buy.lua] Недостаточно ресурсов. user_id: %d, X: %d, Y: %d, money: %s/%s, energy: %s/2",
                    user_id, x, y, tostring(money), tostring(current_price), tostring(energy)))
            tx_error = "common.not_enough_resources"
            error(tx_error)
        end

        local updated, update_err = user_set_key(user_id, [[
            money = money - ?,
            energy = energy - ?,
            creation_cost = ?
        ]], {current_price, 2, new_price})
        if not updated then
            tx_error = update_err or "common.deduct_failed"
            error(tx_error)
        end
    end)

    if not ok then
        local message = tx_error or tostring(err)
        logs:write("error",
            string.format("[services/grid/cell/buy.lua] Покупка клетки не выполнена. user_id: %d, X: %d, Y: %d, ошибка: %s",
                user_id, x, y, message))
        return nil, message
    end

    logs:write("info",
        string.format("[services/grid/cell/buy.lua] Ресурсы за клетку списаны. user_id: %d, X: %d, Y: %d",
            user_id, x, y))

    return true
end

return buy