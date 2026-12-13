-- game/services/grid/unit/move.lua
local logs = require("luhtp.logs")
local unit_delay = require("states.unit.delay")
local delay_next_unlock_time = require("services.grid.delay.next_unlock_time")
local transaction = require("services.transaction")
local unit_stat = require("states.unit.stat")
local unit_in_range = require("services.grid.unit.range")
local grid_get_key = require("services.grid.get_key")
local grid_set_key = require("services.grid.set_key")
local user_pay_energy = require("services.user.energy")
local squads_sub = require("services.user.squads.sub")
local member_clan = require("services.clans.member_clan")
local neutral_id = require("states.grid.neutral").id

local move = function (x, y, tx, ty, user_id)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/move.lua] x не является целым числом. x: %s, тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end

    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/move.lua] y не является целым числом. y: %s, тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    if type(tx) ~= "number" or tx % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/move.lua] tx не является целым числом. tx: %s, тип: %s",
                tostring(tx), type(tx)))
        return nil, "common.x_invalid"
    end

    if type(ty) ~= "number" or ty % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/move.lua] ty не является целым числом. ty: %s, тип: %s",
                tostring(ty), type(ty)))
        return nil, "common.y_invalid"
    end

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/move.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end

    if x == tx and y == ty then
        logs:write("warning", string.format(
            "[services/grid/unit/move.lua] Попытка переместиться на ту же клетку. user_id: %d, x: %d, y: %d",
                user_id, x, y))
        return nil, "unit.move_self"
    end

    local source, source_err = grid_get_key(x, y, "army_id, army_type, army_count, unit_timer, invader_id", true)

    if not source then
        logs:write("warning", string.format(
            "[services/grid/unit/move.lua] Исходный юнит не найден. x: %d, y: %d, ошибка: %s",
                x, y, tostring(source_err)))
        return nil, "unit.not_found"
    end

    local army_id = source[1]
    local army_type = source[2]
    local army_count = source[3]
    local unit_timer = source[4]
    local source_invader_id = source[5]

    if type(army_type) ~= "number" or army_type < 0 or type(army_count) ~= "number" or army_count <= 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/move.lua] Некорректные данные исходной армии. x: %d, y: %d, army_type: %s, army_count: %s",
                x, y, tostring(army_type), tostring(army_count)))
        return nil, "unit.not_found"
    end

    if army_id ~= user_id then
        logs:write("warning", string.format(
            "[services/grid/unit/move.lua] Попытка переместить чужой юнит. user_id: %d, army_id: %s, x: %d, y: %d",
                user_id, tostring(army_id), x, y))
        return nil, "unit.not_own"
    end

    if type(unit_timer) == "number" and unit_timer > os.time() then
        logs:write("warning", string.format(
            "[services/grid/unit/move.lua] Юнит занят. user_id: %d, x: %d, y: %d, unit_timer: %d",
                user_id, x, y, unit_timer))
        return nil, "unit.busy"
    end

    local stat = unit_stat[army_type]
    local move_range = stat and stat.move or 0

    if not unit_in_range(x, y, tx, ty, move_range) then
        logs:write("warning", string.format(
            "[services/grid/unit/move.lua] Цель вне зоны перемещения. user_id: %d, x: %d, y: %d, tx: %d, ty: %d, range: %d",
                user_id, x, y, tx, ty, move_range))
        return nil, "unit.move_range"
    end

    local target, target_err = grid_get_key(tx, ty, "user_id, invader_id, army_id, army_type, army_count", true)

    if not target then
        logs:write("warning", string.format(
            "[services/grid/unit/move.lua] Целевая клетка не найдена. tx: %d, ty: %d, ошибка: %s",
                tx, ty, tostring(target_err)))
        return nil, "grid.cell_not_found"
    end

    local target_user_id = target[1]
    local target_invader_id = target[2]
    local target_army_id = target[3]
    local target_army_type = target[4]
    local target_army_count = target[5]

    local target_owner_id = nil

    if type(target_user_id) == "number" and target_user_id % 1 == 0 and target_user_id ~= neutral_id then
        target_owner_id = target_user_id
    end

    local target_has_army = type(target_army_type) == "number"
        and type(target_army_count) == "number"
        and target_army_count > 0

    local move_allowed = target_owner_id == user_id and target_invader_id == nil

    if not move_allowed and type(source_invader_id) == "number" and source_invader_id % 1 == 0 then
        move_allowed = target_invader_id == source_invader_id
    end

    if not move_allowed and source_invader_id == nil then
        move_allowed = target_invader_id == user_id
    end

    if not move_allowed then
        local my_clan = member_clan(user_id)

        if my_clan then
            local foreign_flag = false

            if type(source_invader_id) == "number" and source_invader_id % 1 == 0
                and source_invader_id ~= user_id then
                local flag_clan = member_clan(source_invader_id)
                foreign_flag = flag_clan ~= my_clan
            end

            if not foreign_flag then
                if target_invader_id == nil
                    and target_owner_id ~= nil and target_owner_id ~= user_id then
                    if member_clan(target_owner_id) == my_clan then
                        move_allowed = true
                    end
                elseif type(target_invader_id) == "number" and target_invader_id % 1 == 0 then
                    local network_clan

                    if target_invader_id == user_id then
                        network_clan = my_clan
                    else
                        network_clan = member_clan(target_invader_id)
                    end

                    if network_clan == my_clan then
                        move_allowed = true
                    end
                end
            end
        end
    end

    if not move_allowed then
        logs:write("warning", string.format(
            "[services/grid/unit/move.lua] Перемещение на чужую клетку запрещено. user_id: %d, tx: %d, ty: %d, owner: %s, invader: %s, флаг: %s",
                user_id, tx, ty, tostring(target_user_id), tostring(target_invader_id), tostring(source_invader_id)))
        return nil, "unit.move_forbidden"
    end

    local is_merge = false
    local final_count = army_count

    if target_has_army then
        if target_army_id ~= user_id then
            logs:write("warning", string.format(
                "[services/grid/unit/move.lua] Целевая клетка занята чужой армией. user_id: %d, tx: %d, ty: %d, target_army_id: %s",
                    user_id, tx, ty, tostring(target_army_id)))
            return nil, "unit.army_exists"
        end

        if target_army_type ~= army_type then
            logs:write("warning", string.format(
                "[services/grid/unit/move.lua] Нельзя объединить армии разных типов. user_id: %d, tx: %d, ty: %d, source_type: %d, target_type: %s",
                    user_id, tx, ty, army_type, tostring(target_army_type)))
            return nil, "unit.army_exists"
        end

        is_merge = true
        final_count = target_army_count + army_count
    end

    local unlock_time = delay_next_unlock_time(unit_delay.seconds)

    local tx_error

    local tx_callback = function ()
        local ok_energy, energy_err = user_pay_energy(user_id, 1)

        if not ok_energy then
            tx_error = energy_err or "common.not_enough_energy"
            logs:write("warning", string.format(
                "[services/grid/unit/move.lua] Оплата энергией не выполнена. user_id: %d, x: %d, y: %d, tx: %d, ty: %d, ошибка: %s",
                    user_id, x, y, tx, ty, tostring(energy_err)))
            error(tx_error)
        end

        local ok

        if is_merge then
            ok = grid_set_key(tx, ty, "army_count = ?, unit_timer = ?", { final_count, unlock_time })

            if not ok then
                tx_error = "unit.move_failed"
                logs:write("error", string.format(
                    "[services/grid/unit/move.lua] Ошибка слияния армий. tx: %d, ty: %d",
                        tx, ty))
                error(tx_error)
            end

            local ok_squads, squads_err = squads_sub(user_id)

            if not ok_squads then
                tx_error = squads_err or "user.update_failed"
                logs:write("error", string.format(
                    "[services/grid/unit/move.lua] Ошибка уменьшения счётчика отрядов при слиянии. user_id: %d, tx: %d, ty: %d, ошибка: %s",
                        user_id, tx, ty, tostring(squads_err)))
                error(tx_error)
            end
        else
            ok = grid_set_key(tx, ty, "army_id = ?, army_type = ?, army_count = ?, unit_timer = ?",
                { user_id, army_type, army_count, unlock_time })

            if not ok then
                tx_error = "unit.move_failed"
                logs:write("error", string.format(
                    "[services/grid/unit/move.lua] Ошибка перемещения армии. tx: %d, ty: %d",
                        tx, ty))
                error(tx_error)
            end
        end

        ok = grid_set_key(x, y, "army_id = NULL, army_type = NULL, army_count = NULL, unit_timer = NULL")

        if not ok then
            tx_error = "unit.move_failed"
            logs:write("error", string.format(
                "[services/grid/unit/move.lua] Ошибка очистки исходной клетки. x: %d, y: %d",
                    x, y))
            error(tx_error)
        end
    end

    local ok, transaction_err = transaction("services/grid/unit/move.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(transaction_err)

        logs:write("error", string.format(
            "[services/grid/unit/move.lua] Ошибка перемещения. user_id: %d, x: %d, y: %d, tx: %d, ty: %d, ошибка: %s",
                user_id, x, y, tx, ty, message))

        return nil, tx_error or "unit.move_failed"
    end

    logs:write("info", string.format(
        "[services/grid/unit/move.lua] %s. user_id: %d, x: %d, y: %d, tx: %d, ty: %d, army_type: %d, count: %s",
            is_merge and "Армии объединены" or "Армия перемещена", user_id, x, y, tx, ty, army_type, tostring(final_count)))

    return true
end

return move