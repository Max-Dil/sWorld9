-- game/services/grid/cell/revolt.lua
local logs = require("luhtp.logs")
local transaction = require("services.transaction")
local grid_get_key = require("services.grid.get_key")
local grid_set_key = require("services.grid.set_key")
local user_pay = require("services.user.pay")
local user_set_key = require("services.user.set_key")
local squads_bump_limit = require("services.user.squads").bump_limit
local quest_progress = require("services.quests.progress")

local REVOLT_ENERGY = 32

local revolt = function (user_id, x, y)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/revolt.lua] user_id должен быть целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/revolt.lua] Позиция x должна быть целым числом. X: %s, тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/revolt.lua] Позиция y должна быть целым числом. Y: %s, тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local invader_id
    local tx_error
    local ok, err = transaction("services/grid/cell/revolt.lua", function()
        local row, row_err = grid_get_key(x, y, "user_id, invader_id", true)

        if not row then
            tx_error = row_err or "grid.cell_data_not_found"
            error(tx_error)
        end

        local cell_user_id = row[1]
        local cell_invader_id = row[2]

        if cell_user_id ~= user_id then
            logs:write("warning",
                string.format("[services/grid/cell/revolt.lua] Клетка принадлежит другому игроку. user_id: %d, владелец: %s, X: %d, Y: %d",
                    user_id, tostring(cell_user_id), x, y))
            tx_error = "grid.cell_not_own"
            error(tx_error)
        end

        if type(cell_invader_id) ~= "number" or cell_invader_id % 1 ~= 0 or cell_invader_id == user_id then
            logs:write("warning",
                string.format("[services/grid/cell/revolt.lua] Клетка не захвачена. user_id: %d, invader_id: %s, X: %d, Y: %d",
                    user_id, tostring(cell_invader_id), x, y))
            tx_error = "grid.revolt_not_captured"
            error(tx_error)
        end

        local ok_pay, pay_err = user_pay(user_id, nil, REVOLT_ENERGY)

        if not ok_pay then
            tx_error = pay_err or "common.not_enough_energy"
            logs:write("warning",
                string.format("[services/grid/cell/revolt.lua] Оплата восстания не выполнена. user_id: %d, X: %d, Y: %d, ошибка: %s",
                    user_id, x, y, tostring(pay_err)))
            error(tx_error)
        end

        local ok_counter, counter_err = user_set_key(cell_invader_id, "captured_territories = MAX(captured_territories - 1, 0)")

        if not ok_counter then
            tx_error = counter_err or "user.update_failed"
            logs:write("error",
                string.format("[services/grid/cell/revolt.lua] Ошибка уменьшения счётчика захваченных клеток. invader_id: %d, X: %d, Y: %d, ошибка: %s",
                    cell_invader_id, x, y, tostring(counter_err)))
            error(tx_error)
        end

        local ok_limit, limit_err = squads_bump_limit(cell_invader_id)

        if not ok_limit then
            tx_error = limit_err or "user.update_failed"
            logs:write("error",
                string.format("[services/grid/cell/revolt.lua] Ошибка пересчёта лимита отрядов захватчика. invader_id: %d, X: %d, Y: %d, ошибка: %s",
                    cell_invader_id, x, y, tostring(limit_err)))
            error(tx_error)
        end

        local ok_invader, invader_err = grid_set_key(x, y, "invader_id = NULL")

        if not ok_invader then
            tx_error = invader_err or "grid.update_failed"
            logs:write("error",
                string.format("[services/grid/cell/revolt.lua] Ошибка возврата клетки владельцу. user_id: %d, invader_id: %d, X: %d, Y: %d, ошибка: %s",
                    user_id, cell_invader_id, x, y, tostring(invader_err)))
            error(tx_error)
        end

        invader_id = cell_invader_id
    end)

    if not ok then
        local message = tx_error or tostring(err)
        logs:write("warning",
            string.format("[services/grid/cell/revolt.lua] Восстание не выполнено. user_id: %d, X: %d, Y: %d, ошибка: %s",
                user_id, x, y, message))
        return nil, message
    end

    logs:write("info",
        string.format("[services/grid/cell/revolt.lua] Восстание выполнено. user_id: %d, invader_id: %d, X: %d, Y: %d, энергия: %d",
            user_id, invader_id, x, y, REVOLT_ENERGY))

    quest_progress.add(user_id, "revolt", 1)
    quest_progress.add(user_id, "revolt_cells", 1)

    return true, invader_id
end

return revolt