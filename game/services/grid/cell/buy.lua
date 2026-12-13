-- game/services/grid/cell/buy.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local cell_check = require("services.grid.cell.check")
local cell_price = require("services.grid.cell.price")
local capital_check = require("services.grid.capital.check")
local user_get_key = require("services.user.get_key")
local user_set_key = require("services.user.set_key")
local transaction = require("services.transaction")
local clans_progress_add = require("services.clans.progress.add")

local read_neighbors = function (x, y)
    local stmt, err = sqlite:prepare([[
        SELECT user_id, invader_id FROM cells
        WHERE (x = ? AND y = ?) OR (x = ? AND y = ?) OR (x = ? AND y = ?) OR (x = ? AND y = ?);
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/grid/cell/buy.lua] Ошибка подготовки запроса соседей. X: %d, Y: %d, ошибка: %s",
                x, y, tostring(err)))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(x - 1, y, x + 1, y, x, y - 1, x, y + 1)

    local res = stmt:step()

    if res ~= sqlite.ROW and res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/grid/cell/buy.lua] Ошибка получения соседних клеток. X: %d, Y: %d, код: %s, ошибка: %s",
                x, y, tostring(res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    local neighbors = {}

    while res == sqlite.ROW do
        neighbors[#neighbors + 1] = { stmt:get_value(0), stmt:get_value(1) }
        res = stmt:step()
    end

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/grid/cell/buy.lua] Ошибка чтения соседних клеток. X: %d, Y: %d, код: %s, ошибка: %s",
                x, y, tostring(res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    return neighbors
end

local resolve_invader = function (user_id, x, y)
    local neighbors, err = read_neighbors(x, y)

    if not neighbors then
        return nil, nil, err
    end

    local pool = {}
    local pool_set = {}
    local has_own = false
    local has_free = false
    local has_captured = false

    for i = 1, #neighbors do
        local cell_user_id = neighbors[i][1]
        local cell_invader_id = neighbors[i][2]

        if cell_user_id == user_id then
            has_own = true

            if cell_invader_id == nil then
                has_free = true
            elseif type(cell_invader_id) == "number"
                and cell_invader_id ~= user_id
                and not pool_set[cell_invader_id] then
                pool_set[cell_invader_id] = true
                pool[#pool + 1] = cell_invader_id
            end
        elseif cell_invader_id == user_id and type(cell_user_id) == "number" then
            has_captured = true
        end
    end

    if has_own then
        if has_free or #pool == 0 then
            return nil, 2
        end

        return pool[math.random(#pool)], 2
    end

    if has_captured then
        return nil, 32
    end

    logs:write("warning", string.format(
        "[services/grid/cell/buy.lua] Рядом нет своих клеток. user_id: %d, X: %d, Y: %d",
            user_id, x, y))
    return nil, nil, "grid.cell_not_adjacent"
end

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

    local invader_id
    local energy_cost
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

        local capital_zone, capital_err = capital_check(user_id, x, y)
        if capital_zone == nil then
            tx_error = capital_err or "common.execute_failed"
            error(tx_error)
        end
        if capital_zone then
            logs:write("warning",
                string.format("[services/grid/cell/buy.lua] Клетка находится в зоне чужой мерии. user_id: %d, X: %d, Y: %d",
                    user_id, x, y))
            tx_error = "grid.capital_zone"
            error(tx_error)
        end

        local current_price, new_price = cell_price(user_id, x, y)
        if not current_price then
            tx_error = new_price or "common.execute_failed"
            error(tx_error)
        end

        local resolved, cost, invader_err = resolve_invader(user_id, x, y)

        if invader_err then
            tx_error = invader_err
            error(tx_error)
        end

        invader_id = resolved
        energy_cost = cost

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
        if money < current_price or energy < energy_cost then
            logs:write("warning",
                string.format("[services/grid/cell/buy.lua] Недостаточно ресурсов. user_id: %d, X: %d, Y: %d, money: %s/%s, energy: %s/%s",
                    user_id, x, y, tostring(money), tostring(current_price), tostring(energy), tostring(energy_cost)))
            tx_error = "common.not_enough_resources"
            error(tx_error)
        end

        local updated, update_err = user_set_key(user_id, [[
            money = money - ?,
            energy = energy - ?,
            creation_cost = ?
        ]], {current_price, energy_cost, new_price})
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

    clans_progress_add(user_id, "buy_cells", 1)

    logs:write("info",
        string.format("[services/grid/cell/buy.lua] Ресурсы за клетку списаны. user_id: %d, X: %d, Y: %d, energy: %d, invader_id: %s",
            user_id, x, y, energy_cost, tostring(invader_id)))

    return true, invader_id
end

return buy