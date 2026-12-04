-- game/services/grid/destroy.lua
local logs = require("luhtp.logs")
local delay_seconds = require("services.grid.delay.seconds")
local cell_check = require("services.grid.cell.check")
local build_get = require("services.grid.build.get")
local build_type_id = require("states.build.type_id")
local grid_get_key = require("services.grid.get_key")
local grid_remove = require("services.grid.remove")
local user_get_key = require("services.user.get_key")
local user_set_key = require("services.user.set_key")
local user_pay_energy = require("services.user.energy")
local transaction = require("services.transaction")
local quest_progress_add = require("services.quests.progress.add")

local destroy = function (user_id, x, y)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/destroy.lua] user_id должен быть целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/destroy.lua] Позиция x должна быть целым числом. X: %s, тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/destroy.lua] Позиция y должна быть целым числом. Y: %s, тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local tx_error
    local ok, err = transaction("services/grid/destroy.lua", function()
        local cell_exists = cell_check(x, y)

        if not cell_exists then
            tx_error = "grid.cell_not_found"
            logs:write("warning",
                string.format("[services/grid/destroy.lua] Пытались уничтожить несуществующую клетку. user_id: %d, X: %d, Y: %d",
                    user_id, x, y))
            error(tx_error)
        end

        local row, get_err = grid_get_key(x, y, "user_id", true)

        if not row then
            tx_error = get_err or "common.execute_failed"
            logs:write("error",
                string.format("[services/grid/destroy.lua] Ошибка получения владельца клетки. user_id: %d, X: %d, Y: %d, ошибка: %s",
                    user_id, x, y, tostring(get_err)))
            error(tx_error)
        end

        if row[1] ~= user_id then
            tx_error = "grid.cell_not_own"
            logs:write("warning",
                string.format("[services/grid/destroy.lua] Клетка не принадлежит игроку. user_id: %d, владелец: %s, X: %d, Y: %d",
                    user_id, tostring(row[1]), x, y))
            error(tx_error)
        end

        local build, build_err = build_get(x, y)

        if not build and build_err and build_err ~= "build.not_found" then
            tx_error = build_err
            logs:write("error",
                string.format("[services/grid/destroy.lua] Ошибка проверки здания на клетке. user_id: %d, X: %d, Y: %d, ошибка: %s",
                    user_id, x, y, tostring(build_err)))
            error(tx_error)
        end

        if build and build.build_type == build_type_id.capital then
            tx_error = "build.capital_protected"
            logs:write("warning",
                string.format("[services/grid/destroy.lua] На клетке стоит Мерия, уничтожение клетки запрещено. user_id: %d, X: %d, Y: %d",
                    user_id, x, y))
            error(tx_error)
        end

        local user_row, user_err = user_get_key(user_id, "cell_remove_at", true)

        if not user_row then
            tx_error = user_err or "common.player_not_found"
            logs:write("error",
                string.format("[services/grid/destroy.lua] Ошибка получения данных игрока. user_id: %d, ошибка: %s",
                    user_id, tostring(user_err)))
            error(tx_error)
        end

        local last_remove = user_row[1]

        if type(last_remove) == "number" and last_remove > 0 and os.time() - last_remove < delay_seconds() then
            tx_error = "grid.cell_remove_cooldown"
            logs:write("warning",
                string.format("[services/grid/destroy.lua] Кулдаун удаления клетки ещё не прошёл. user_id: %d, последнее удаление: %d, X: %d, Y: %d",
                    user_id, last_remove, x, y))
            error(tx_error)
        end

        local ok_energy, energy_err = user_pay_energy(user_id, 1)

        if not ok_energy then
            tx_error = energy_err or "common.not_enough_energy"
            logs:write("warning",
                string.format("[services/grid/destroy.lua] Оплата энергией не выполнена. user_id: %d, X: %d, Y: %d, ошибка: %s",
                    user_id, x, y, tostring(energy_err)))
            error(tx_error)
        end

        local ok_remove, remove_err = grid_remove(x, y)

        if not ok_remove then
            tx_error = remove_err or "grid.cell_remove_failed"
            logs:write("error",
                string.format("[services/grid/destroy.lua] Ошибка удаления клетки. user_id: %d, X: %d, Y: %d, ошибка: %s",
                    user_id, x, y, tostring(remove_err)))
            error(tx_error)
        end

        local updated_at, at_err = user_set_key(user_id, "cell_remove_at = ?", os.time())

        if not updated_at then
            tx_error = at_err or "grid.cell_remove_failed"
            logs:write("error",
                string.format("[services/grid/destroy.lua] Ошибка обновления времени удаления клетки. user_id: %d, ошибка: %s",
                    user_id, tostring(at_err)))
            error(tx_error)
        end
    end)

    if not ok then
        local message = tx_error or tostring(err)
        logs:write("error",
            string.format("[services/grid/destroy.lua] Уничтожение клетки не выполнено. user_id: %s, X: %d, Y: %d, ошибка: %s",
                tostring(user_id), x, y, message))
        return nil, message
    end

    logs:write("info",
        string.format("[services/grid/destroy.lua] Клетка уничтожена. user_id: %d, X: %d, Y: %d",
            user_id, x, y))

    quest_progress_add(user_id, "destroy_cell", 1)

    return true
end

return destroy