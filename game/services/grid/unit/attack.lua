-- game/services/grid/unit/attack.lua
local logs = require("luhtp.logs")
local config = require("libs.config")
local transaction = require("services.transaction")
local unit_stat = require("states.unit.stat")
local grid_get_key = require("services.grid.get_key")
local grid_set_key = require("services.grid.set_key")
local user_pay_energy = require("services.user.energy")

local attack = function (x, y, tx, ty, user_id)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] x не является целым числом. x: %s, тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end

    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] y не является целым числом. y: %s, тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    if type(tx) ~= "number" or tx % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] tx не является целым числом. tx: %s, тип: %s",
                tostring(tx), type(tx)))
        return nil, "common.x_invalid"
    end

    if type(ty) ~= "number" or ty % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] ty не является целым числом. ty: %s, тип: %s",
                tostring(ty), type(ty)))
        return nil, "common.y_invalid"
    end

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end

    if x == tx and y == ty then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] Попытка атаковать собственную клетку. user_id: %d, x: %d, y: %d",
                user_id, x, y))
        return nil, "unit.attack_own"
    end

    local source, source_err = grid_get_key(x, y, "army_id, army_type, army_count, unit_timer", true)

    if not source then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] Исходный юнит не найден. x: %d, y: %d, ошибка: %s",
                x, y, tostring(source_err)))
        return nil, "unit.not_found"
    end

    local army_id = source[1]
    local army_type = source[2]
    local army_count = source[3]
    local unit_timer = source[4]

    if type(army_type) ~= "number" or army_type < 0 or type(army_count) ~= "number" or army_count <= 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] Некорректные данные исходной армии. x: %d, y: %d, army_type: %s, army_count: %s",
                x, y, tostring(army_type), tostring(army_count)))
        return nil, "unit.not_found"
    end

    if army_id ~= user_id then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] Попытка атаковать чужим юнитом. user_id: %d, army_id: %s, x: %d, y: %d",
                user_id, tostring(army_id), x, y))
        return nil, "unit.not_own"
    end

    if type(unit_timer) == "number" and unit_timer > os.time() then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] Юнит занят. user_id: %d, x: %d, y: %d, unit_timer: %d",
                user_id, x, y, unit_timer))
        return nil, "unit.busy"
    end

    local stat = unit_stat[army_type]
    local attack_range = stat and stat.distance or 0
    local distance = math.max(math.abs(x - tx), math.abs(y - ty))

    if distance < 1 or distance > attack_range then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] Цель вне зоны атаки. user_id: %d, x: %d, y: %d, tx: %d, ty: %d, range: %d",
                user_id, x, y, tx, ty, attack_range))
        return nil, "unit.attack_range"
    end

    local target, target_err = grid_get_key(tx, ty, "user_id", true)

    if not target then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] Целевая клетка не найдена. tx: %d, ty: %d, ошибка: %s",
                tx, ty, tostring(target_err)))
        return nil, "grid.cell_not_found"
    end

    local target_user_id = target[1]

    if target_user_id == nil then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] Целевая клетка не имеет владельца. user_id: %d, tx: %d, ty: %d",
                user_id, tx, ty))
        return nil, "unit.attack_neutral"
    end

    if target_user_id == user_id then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] Нельзя атаковать собственную клетку. user_id: %d, tx: %d, ty: %d",
                user_id, tx, ty))
        return nil, "unit.attack_own"
    end

    local delay_hours = config.get_number("MOVE_DELAY_HOURS") or 2
    local unlock_time = os.time() + math.floor(delay_hours * 3600)

    local tx_error

    local tx_callback = function ()
        local ok_energy, energy_err = user_pay_energy(user_id, 1)

        if not ok_energy then
            tx_error = energy_err or "common.not_enough_energy"
            logs:write("warning", string.format(
                "[services/grid/unit/attack.lua] Оплата энергией не выполнена. user_id: %d, x: %d, y: %d, tx: %d, ty: %d, ошибка: %s",
                    user_id, x, y, tx, ty, tostring(energy_err)))
            error(tx_error)
        end

        local ok = grid_set_key(x, y, "unit_timer = ?", { unlock_time })

        if not ok then
            tx_error = "unit.attack_failed"
            logs:write("error", string.format(
                "[services/grid/unit/attack.lua] Ошибка установки таймера юниту. x: %d, y: %d",
                    x, y))
            error(tx_error)
        end
    end

    local ok, transaction_err = transaction("services/grid/unit/attack.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(transaction_err)

        logs:write("error", string.format(
            "[services/grid/unit/attack.lua] Ошибка атаки. user_id: %d, x: %d, y: %d, tx: %d, ty: %d, ошибка: %s",
                user_id, x, y, tx, ty, message))

        return nil, "unit.attack_failed"
    end

    logs:write("info", string.format(
        "[services/grid/unit/attack.lua] Атака выполнена (заглушка). user_id: %d, x: %d, y: %d, tx: %d, ty: %d, army_type: %d",
            user_id, x, y, tx, ty, army_type))

    return true, army_type
end

return attack