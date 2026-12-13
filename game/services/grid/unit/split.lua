-- game/services/grid/unit/split.lua
local logs = require("luhtp.logs")
local unit_delay = require("states.unit.delay")
local delay_next_unlock_time = require("services.grid.delay.next_unlock_time")
local transaction = require("services.transaction")
local grid_get_key = require("services.grid.get_key")
local grid_set_key = require("services.grid.set_key")
local user_pay_energy = require("services.user.energy")
local squads_check_add = require("services.user.squads.check_add")
local member_clan = require("services.clans.member_clan")
local quest_progress_add = require("services.quests.progress.add")

local directions = {
    { 1, 0 },
    { -1, 0 },
    { 0, 1 },
    { 0, -1 },
    { 1, 1 },
    { -1, -1 },
    { 1, -1 },
    { -1, 1 },
}

local split = function (x, y, amount, user_id)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/split.lua] x не является целым числом. x: %s, тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end

    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/split.lua] y не является целым числом. y: %s, тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    if type(amount) ~= "number" or amount % 1 ~= 0 or amount <= 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/split.lua] amount должен быть положительным целым числом. amount: %s, тип: %s",
                tostring(amount), type(amount)))
        return nil, "unit.count_invalid"
    end

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/split.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end

    local source, source_err = grid_get_key(x, y, "army_id, army_type, army_count, unit_timer, invader_id", true)

    if not source then
        logs:write("warning", string.format(
            "[services/grid/unit/split.lua] Исходный юнит не найден. x: %d, y: %d, ошибка: %s",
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
            "[services/grid/unit/split.lua] Некорректные данные исходной армии. x: %d, y: %d, army_type: %s, army_count: %s",
                x, y, tostring(army_type), tostring(army_count)))
        return nil, "unit.not_found"
    end

    if army_id ~= user_id then
        logs:write("warning", string.format(
            "[services/grid/unit/split.lua] Попытка разделить чужой юнит. user_id: %d, army_id: %s, x: %d, y: %d",
                user_id, tostring(army_id), x, y))
        return nil, "unit.not_own"
    end

    if type(unit_timer) == "number" and unit_timer > os.time() then
        logs:write("warning", string.format(
            "[services/grid/unit/split.lua] Юнит занят. user_id: %d, x: %d, y: %d, unit_timer: %d",
                user_id, x, y, unit_timer))
        return nil, "unit.busy"
    end

    if amount >= army_count then
        logs:write("warning", string.format(
            "[services/grid/unit/split.lua] Нельзя отделить столько же или больше юнитов, чем есть в отряде. user_id: %d, x: %d, y: %d, amount: %d, count: %s",
                user_id, x, y, amount, tostring(army_count)))
        return nil, "unit.split_too_many"
    end

    local target_x
    local target_y

    local my_clan = member_clan(user_id)
    local foreign_flag = false

    if my_clan and type(source_invader_id) == "number" and source_invader_id % 1 == 0
        and source_invader_id ~= user_id then
        local flag_clan = member_clan(source_invader_id)
        foreign_flag = flag_clan ~= my_clan
    end

    for i = 1, #directions do
        local nx = x + directions[i][1]
        local ny = y + directions[i][2]

        local cell = grid_get_key(nx, ny, "user_id, invader_id, army_id, army_type, army_count", true)

        if cell then
            local cell_user_id = cell[1]
            local cell_invader_id = cell[2]
            local cell_army_type = cell[4]
            local cell_army_count = cell[5]

            local has_army = type(cell_army_type) == "number"
                and type(cell_army_count) == "number"
                and cell_army_count > 0

            local flag_allowed = type(source_invader_id) == "number"
                and source_invader_id % 1 == 0
                and cell_invader_id == source_invader_id

            local mine_allowed = source_invader_id == nil
                and type(cell_invader_id) == "number"
                and cell_invader_id % 1 == 0
                and cell_invader_id == user_id

            local clan_allowed = false

            if not has_army and not foreign_flag and my_clan then
                if cell_invader_id == nil
                    and type(cell_user_id) == "number" and cell_user_id % 1 == 0
                    and cell_user_id ~= user_id then
                    clan_allowed = member_clan(cell_user_id) == my_clan
                elseif type(cell_invader_id) == "number" and cell_invader_id % 1 == 0 then
                    local network_clan

                    if cell_invader_id == user_id then
                        network_clan = my_clan
                    else
                        network_clan = member_clan(cell_invader_id)
                    end

                    clan_allowed = network_clan == my_clan
                end
            end

            if not has_army and ((cell_user_id == user_id and cell_invader_id == nil) or flag_allowed or mine_allowed or clan_allowed) then
                target_x = nx
                target_y = ny
                break
            end
        end
    end

    if not target_x or not target_y then
        logs:write("warning", string.format(
            "[services/grid/unit/split.lua] Нет свободной своей клетки для отделения. user_id: %d, x: %d, y: %d, флаг: %s",
                user_id, x, y, tostring(source_invader_id)))
        return nil, "unit.split_no_free_cells"
    end

    local unlock_time = delay_next_unlock_time(unit_delay.seconds)

    local tx_error

    local tx_callback = function ()
        local ok_squads, squads_err = squads_check_add(user_id)

        if not ok_squads then
            tx_error = squads_err or "unit.squads_limit"
            logs:write("warning", string.format(
                "[services/grid/unit/split.lua] Лимит отрядов не позволяет разделить отряд. user_id: %d, x: %d, y: %d, amount: %d, ошибка: %s",
                    user_id, x, y, amount, tostring(squads_err)))
            error(tx_error)
        end

        local ok_energy, energy_err = user_pay_energy(user_id, 1)

        if not ok_energy then
            tx_error = energy_err or "common.not_enough_energy"
            logs:write("warning", string.format(
                "[services/grid/unit/split.lua] Оплата энергией не выполнена. user_id: %d, x: %d, y: %d, amount: %d, ошибка: %s",
                    user_id, x, y, amount, tostring(energy_err)))
            error(tx_error)
        end

        local ok = grid_set_key(x, y, "army_count = army_count - ?, unit_timer = ?", { amount, unlock_time })

        if not ok then
            tx_error = "unit.split_failed"
            logs:write("error", string.format(
                "[services/grid/unit/split.lua] Ошибка списания юнитов исходного отряда. x: %d, y: %d, amount: %d",
                    x, y, amount))
            error(tx_error)
        end

        ok = grid_set_key(target_x, target_y, "army_id = ?, army_type = ?, army_count = ?, unit_timer = ?",
            { user_id, army_type, amount, unlock_time })

        if not ok then
            tx_error = "unit.split_failed"
            logs:write("error", string.format(
                "[services/grid/unit/split.lua] Ошибка создания отделённого отряда. x: %d, y: %d, amount: %d",
                    target_x, target_y, amount))
            error(tx_error)
        end
    end

    local ok, transaction_err = transaction("services/grid/unit/split.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(transaction_err)

        logs:write("error", string.format(
            "[services/grid/unit/split.lua] Ошибка разделения. user_id: %d, x: %d, y: %d, amount: %d, ошибка: %s",
                user_id, x, y, amount, message))

        return nil, tx_error or "unit.split_failed"
    end

    logs:write("info", string.format(
        "[services/grid/unit/split.lua] Отряд разделён. user_id: %d, x: %d, y: %d, tx: %d, ty: %d, amount: %d, army_type: %d",
            user_id, x, y, target_x, target_y, amount, army_type))

    quest_progress_add(user_id, "split_unit", 1)

    return true, target_x, target_y
end

return split