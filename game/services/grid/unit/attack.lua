-- game/services/grid/unit/attack.lua
local logs = require("luhtp.logs")
local unit_delay = require("states.unit.delay")
local delay_next_unlock_time = require("services.grid.delay.next_unlock_time")
local transaction = require("services.transaction")
local round = require("libs.round")
local unit_stat = require("states.unit.stat")
local unit_shell = require("states.unit.shell")
local unit_ability = require("states.unit.ability")
local unit_in_range = require("services.grid.unit.range")
local grid_get_key = require("services.grid.get_key")
local grid_set_key = require("services.grid.set_key")
local user_pay = require("services.user.pay")
local user_set_key = require("services.user.set_key")
local squads_bump_limit = require("services.user.squads.bump_limit")
local resource_id_type = require("states.resource.id_type")
local cell_defense = require("services.grid.cell.defense")
local cell_plunder = require("services.grid.cell.plunder")
local unit_loss = require("services.grid.unit.loss")
local unit_remove = require("services.grid.unit.remove")
local grid_remove = require("services.grid.remove")
local build_get = require("services.grid.build.get")
local build_downgrade = require("services.grid.build.downgrade")
local build_type_id = require("states.build.type_id")
local pact_blocked = require("services.pacts.blocked")
local clan_blocked = require("services.clans.blocked")
local user_protection_is_protected = require("services.user.protection.is_protected")
local clans_progress_add = require("services.clans.progress.add")
local quest_progress_add = require("services.quests.progress.add")
local quest_progress_add_kill = require("services.quests.progress.add_kill")
local neutral_id = require("states.grid.neutral").id

local has_ability = function (army_type, ability)
    local abilities = unit_ability[army_type]

    if type(abilities) ~= "table" then
        return false
    end

    for i = 1, #abilities do
        if abilities[i] == ability then
            return true
        end
    end

    return false
end

local shell_costs = function (army_type, army_count)
    local shells = unit_shell[army_type]
    local costs = {}

    if type(shells) ~= "table" then
        return costs
    end

    for resource_id, amount in pairs(shells) do
        local name = resource_id_type[resource_id]

        if type(name) == "string" and type(amount) == "number" and amount > 0 then
            local total = math.ceil(amount * army_count - 1e-6)

            if total < 1 then
                total = 1
            end

            costs[name] = total
        end
    end

    return costs
end

local damage_count = function (count, hp, damage)
    local new_count = round((count * hp - damage) / hp, 2)

    if new_count > 0 and count - new_count < 0.01 then
        new_count = round(count - 0.01, 2)
    end

    return new_count
end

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

    local attacker_protected, attacker_prot_err = user_protection_is_protected(user_id)

    if not attacker_protected and attacker_prot_err then
        logs:write("error", string.format(
            "[services/grid/unit/attack.lua] Ошибка проверки защиты атакующего. user_id: %d, код: %s",
                user_id, tostring(attacker_prot_err)))
        return nil, attacker_prot_err
    end

    if attacker_protected then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] Игрок под защитой новичка пытается атаковать. user_id: %d, x: %d, y: %d, tx: %d, ty: %d",
                user_id, x, y, tx, ty))
        return nil, "unit.attack_protected_self"
    end

    local source, source_err = grid_get_key(x, y, "army_id, army_type, army_count, unit_timer, invader_id", true)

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
    local source_invader_id = source[5]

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

    if type(stat) ~= "table" then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] Неизвестный тип армии. x: %d, y: %d, army_type: %d",
                x, y, army_type))
        return nil, "unit.army_type_unknown"
    end

    local is_nuclear = has_ability(army_type, "nuclear")
    local attack_range = stat.distance or 0

    if not unit_in_range(x, y, tx, ty, attack_range) then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] Цель вне зоны атаки. user_id: %d, x: %d, y: %d, tx: %d, ty: %d, range: %d",
                user_id, x, y, tx, ty, attack_range))
        return nil, "unit.attack_range"
    end

    local target, target_err = grid_get_key(tx, ty, "user_id, invader_id, army_id, army_type, army_count", true)

    if not target then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] Целевая клетка не найдена. tx: %d, ty: %d, ошибка: %s",
                tx, ty, tostring(target_err)))
        return nil, "grid.cell_not_found"
    end

    local target_user_id = target[1]
    local target_invader_id = target[2]
    local target_army_id = target[3]
    local target_army_type = target[4]
    local target_army_count = target[5]

    local target_player_id = nil

    if type(target_user_id) == "number" and target_user_id % 1 == 0 and target_user_id ~= neutral_id then
        target_player_id = target_user_id
    end

    if not is_nuclear and target_user_id == user_id and target_invader_id == nil then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] Нельзя атаковать полностью собственную клетку. user_id: %d, tx: %d, ty: %d",
                user_id, tx, ty))
        return nil, "unit.attack_own"
    end

    local target_has_army = type(target_army_id) == "number"
        and type(target_army_type) == "number"
        and type(target_army_count) == "number"
        and target_army_count > 0

    if not is_nuclear and target_has_army and target_army_id == user_id then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] На целевой клетке стоит армия игрока. user_id: %d, tx: %d, ty: %d",
                user_id, tx, ty))
        return nil, "unit.attack_own"
    end

    if target_invader_id == user_id and target_has_army and target_army_id ~= user_id then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] Атака юнитов другого игрока на захваченной атакующим территории. user_id: %d, tx: %d, ty: %d, army_id: %d",
                user_id, tx, ty, target_army_id))
        return nil, "unit.attack_vassal"
    end

    local protection_parties = { target_player_id, target_army_id }
    local protection_seen = { [user_id] = true }

    for i = 1, #protection_parties do
        local party_id = protection_parties[i]

        if type(party_id) == "number" and party_id % 1 == 0 and not protection_seen[party_id] then
            protection_seen[party_id] = true

            local is_protected, protected_err = user_protection_is_protected(party_id)

            if not is_protected and protected_err then
                logs:write("error", string.format(
                    "[services/grid/unit/attack.lua] Ошибка проверки защиты цели. user_id: %d, party_id: %d, код: %s",
                        user_id, party_id, tostring(protected_err)))
                return nil, protected_err
            end

            if is_protected then
                logs:write("warning", string.format(
                    "[services/grid/unit/attack.lua] Атака на игрока под защитой новичка запрещена. user_id: %d, tx: %d, ty: %d, party_id: %d",
                        user_id, tx, ty, party_id))
                return nil, "unit.attack_protected"
            end
        end
    end

    local pact_parties = { target_player_id, target_invader_id }
    local pact_seen = { [user_id] = true }

    if target_has_army then
        pact_parties[#pact_parties + 1] = target_army_id
    end

    for i = 1, #pact_parties do
        local party_id = pact_parties[i]

        if type(party_id) == "number" and party_id % 1 == 0 and not pact_seen[party_id] then
            pact_seen[party_id] = true

            local is_blocked, block_err = pact_blocked(user_id, party_id)

            if not is_blocked and block_err then
                logs:write("error", string.format(
                    "[services/grid/unit/attack.lua] Ошибка проверки пакта. user_id: %d, party_id: %d, код: %s",
                        user_id, party_id, tostring(block_err)))
                return nil, block_err
            end

            if is_blocked then
                logs:write("warning", string.format(
                    "[services/grid/unit/attack.lua] Атака запрещена пактом о ненападении. user_id: %d, tx: %d, ty: %d, party_id: %d",
                        user_id, tx, ty, party_id))
                return nil, "unit.attack_pact"
            end
        end
    end

    local clan_parties = { target_player_id, target_invader_id }
    local clan_seen = { [user_id] = true }

    if target_has_army then
        clan_parties[#clan_parties + 1] = target_army_id
    end

    for i = 1, #clan_parties do
        local party_id = clan_parties[i]

        if type(party_id) == "number" and party_id % 1 == 0 and not clan_seen[party_id] then
            clan_seen[party_id] = true

            local is_blocked, block_err = clan_blocked(user_id, party_id)

            if not is_blocked and block_err then
                logs:write("error", string.format(
                    "[services/grid/unit/attack.lua] Ошибка проверки клана. user_id: %d, party_id: %d, код: %s",
                        user_id, party_id, tostring(block_err)))
                return nil, block_err
            end

            if is_blocked then
                logs:write("warning", string.format(
                    "[services/grid/unit/attack.lua] Атака запрещена: цель из вашего клана. user_id: %d, tx: %d, ty: %d, party_id: %d",
                        user_id, tx, ty, party_id))
                return nil, "unit.attack_clan"
            end
        end
    end

    if type(source_invader_id) == "number" and source_invader_id % 1 == 0 then
        local lord_clan_seen = { [source_invader_id] = true }

        for i = 1, #clan_parties do
            local party_id = clan_parties[i]

            if type(party_id) == "number" and party_id % 1 == 0 and not lord_clan_seen[party_id] then
                lord_clan_seen[party_id] = true

                local is_blocked, block_err = clan_blocked(source_invader_id, party_id)

                if not is_blocked and block_err then
                    logs:write("error", string.format(
                        "[services/grid/unit/attack.lua] Ошибка проверки клана лорда. user_id: %d, flag_id: %d, party_id: %d, код: %s",
                            user_id, source_invader_id, party_id, tostring(block_err)))
                    return nil, block_err
                end

                if is_blocked then
                    logs:write("warning", string.format(
                        "[services/grid/unit/attack.lua] Атака запрещена: цель из клана лорда. user_id: %d, tx: %d, ty: %d, flag_id: %d, party_id: %d",
                            user_id, tx, ty, source_invader_id, party_id))
                    return nil, "unit.attack_lord_clan"
                end
            end
        end
    end

    if not is_nuclear
        and type(source_invader_id) == "number" and source_invader_id % 1 == 0 then
        local flag_parties = { target_player_id, target_invader_id }

        if target_has_army then
            flag_parties[#flag_parties + 1] = target_army_id
        end

        for i = 1, #flag_parties do
            if flag_parties[i] == source_invader_id then
                logs:write("warning", string.format(
                    "[services/grid/unit/attack.lua] Атака с клетки под флагом на сторону флага. user_id: %d, tx: %d, ty: %d, flag_id: %d",
                        user_id, tx, ty, source_invader_id))
                return nil, "unit.attack_lord"
            end
        end
    end

    local dx = x - tx
    local dy = y - ty
    local dist_sq = dx * dx + dy * dy

    local can_occupy = not has_ability(army_type, "no_occupation")
    local is_capture = not is_nuclear and not target_has_army
        and can_occupy and dist_sq == 1

    if is_capture and target_invader_id == user_id then
        logs:write("warning", string.format(
            "[services/grid/unit/attack.lua] Захват клетки, уже захваченной игроком. user_id: %d, tx: %d, ty: %d",
                user_id, tx, ty))
        return nil, "unit.attack_invaded"
    end

    if not is_nuclear and not is_capture and not target_has_army then
        local has_target = false

        if (stat.build_damage or 0) > 0 then
            local build = build_get(tx, ty)

            if build then
                has_target = true
            end
        end

        if not has_target then
            logs:write("warning", string.format(
                "[services/grid/unit/attack.lua] На клетке нет целей для атаки. user_id: %d, tx: %d, ty: %d",
                    user_id, tx, ty))
            return nil, "unit.attack_empty"
        end
    end

    if not is_capture and (is_nuclear or (stat.build_damage or 0) > 0) then
        local target_build, build_err = build_get(tx, ty)

        if not target_build and build_err and build_err ~= "build.not_found" then
            logs:write("warning", string.format(
                "[services/grid/unit/attack.lua] Ошибка проверки здания на целевой клетке. tx: %d, ty: %d, ошибка: %s",
                    tx, ty, tostring(build_err)))
            return nil, build_err
        end

        if target_build and target_build.build_type == build_type_id.capital
            and (is_nuclear or not target_has_army) then
            logs:write("warning", string.format(
                "[services/grid/unit/attack.lua] На клетке стоит Мерия, атака не может её разрушить. user_id: %d, tx: %d, ty: %d",
                    user_id, tx, ty))
            return nil, "unit.attack_capital"
        end
    end

    local unlock_time = delay_next_unlock_time(unit_delay.seconds)
    local outcome = {
        x = x,
        y = y,
        tx = tx,
        ty = ty,
        army_type = army_type,
        target_army_type = target_has_army and target_army_type or nil,
        target_owner_id = target_player_id,
        army_owner_id = target_has_army and target_army_id or nil,
        attack_kind = is_nuclear and "nuclear" or (is_capture and "capture" or "battle")
    }

    local tx_error

    local tx_callback = function ()
        local costs = shell_costs(army_type, army_count)
        local ok_pay, pay_err = user_pay(user_id, costs, 1)

        if not ok_pay then
            tx_error = pay_err or "common.not_enough_resources"
            logs:write("warning", string.format(
                "[services/grid/unit/attack.lua] Оплата атаки не выполнена. user_id: %d, x: %d, y: %d, tx: %d, ty: %d, ошибка: %s",
                    user_id, x, y, tx, ty, tostring(pay_err)))
            error(tx_error)
        end

        if is_nuclear then
            local build = build_get(tx, ty)

            if build and build.build_type == build_type_id.capital then
                tx_error = "unit.attack_capital"
                logs:write("warning", string.format(
                    "[services/grid/unit/attack.lua] На цели обнаружена Мерия, ядерная атака отменена. tx: %d, ty: %d",
                        tx, ty))
                error(tx_error)
            end

            if target_has_army then
                local def_stat_nuclear = unit_stat[target_army_type]

                if type(def_stat_nuclear) == "table" then
                    clans_progress_add(user_id, "damage", target_army_count * (def_stat_nuclear.hp or 1))
                end

                clans_progress_add(user_id, "destroy_units", target_army_count)
                quest_progress_add_kill(user_id, target_army_type, target_army_count)
            end

            local ok_rm, rm_err = grid_remove(tx, ty, user_id)

            if not ok_rm then
                tx_error = "grid.cell_remove_failed"
                logs:write("error", string.format(
                    "[services/grid/unit/attack.lua] Ошибка уничтожения клетки ядерной атакой. tx: %d, ty: %d, ошибка: %s",
                        tx, ty, tostring(rm_err)))
                error(tx_error)
            end

            quest_progress_add(user_id, "destroy_cell", 1)

            outcome.cell_removed = true
            outcome.defender_died = target_has_army

            local ok_timer, timer_err = grid_set_key(x, y, "unit_timer = ?", { unlock_time })

            if not ok_timer then
                tx_error = timer_err or "unit.attack_failed"
                logs:write("error", string.format(
                    "[services/grid/unit/attack.lua] Ошибка установки таймера юниту. x: %d, y: %d, ошибка: %s",
                        x, y, tostring(timer_err)))
                error(tx_error)
            end

            return
        end

        if is_capture then
            local credit = user_id

            if type(source_invader_id) == "number" and source_invader_id % 1 == 0 then
                credit = source_invader_id
            end

            local def_value, def_err = cell_defense(tx, ty)

            if not def_value then
                tx_error = def_err or "grid.cell_not_found"
                logs:write("error", string.format(
                    "[services/grid/unit/attack.lua] Не удалось получить защиту клетки. tx: %d, ty: %d, ошибка: %s",
                        tx, ty, tostring(def_err)))
                error(tx_error)
            end

            outcome.defense_damage = def_value

            if target_player_id then
                clans_progress_add(target_player_id, "damage", def_value)
            end

            local hp = stat.hp or 1
            local new_count = damage_count(army_count, hp, def_value)

            if new_count <= 0 then
                local ok_rm, rm_err = unit_remove(x, y)

                if not ok_rm then
                    tx_error = "unit.remove_failed"
                    logs:write("error", string.format(
                        "[services/grid/unit/attack.lua] Ошибка удаления армии при неудачном захвате. x: %d, y: %d, ошибка: %s",
                            x, y, tostring(rm_err)))
                    error(tx_error)
                end

                outcome.attacker_died = true
                return
            end

            local losses = round(army_count - new_count, 2)

            if losses > 0 then
                local ok_loss, loss_err = unit_loss(user_id, army_type, losses)

                if not ok_loss then
                    tx_error = "unit.loss_failed"
                    logs:write("error", string.format(
                        "[services/grid/unit/attack.lua] Ошибка списания потерь при захвате. user_id: %d, army_type: %d, losses: %s, ошибка: %s",
                            user_id, army_type, tostring(losses), tostring(loss_err)))
                    error(tx_error)
                end

                if target_player_id then
                    clans_progress_add(target_player_id, "destroy_units", losses)
                    quest_progress_add_kill(target_player_id, army_type, losses)
                end
            end

            if target_player_id == nil then
                local ok_owner, owner_err = grid_set_key(tx, ty, "user_id = ?", { credit })

                if not ok_owner then
                    tx_error = owner_err or "grid.update_failed"
                    logs:write("error", string.format(
                        "[services/grid/unit/attack.lua] Ошибка назначения владельца нейтральной клетки. tx: %d, ty: %d, credit: %d, ошибка: %s",
                            tx, ty, credit, tostring(owner_err)))
                    error(tx_error)
                end

                local ok_cells, cells_err = user_set_key(credit, "count_cells = count_cells + 1")

                if not ok_cells then
                    tx_error = cells_err or "user.update_failed"
                    logs:write("error", string.format(
                        "[services/grid/unit/attack.lua] Ошибка обновления счётчика клеток. credit: %d, ошибка: %s",
                            credit, tostring(cells_err)))
                    error(tx_error)
                end

                local ok_limit, limit_err = squads_bump_limit(credit)

                if not ok_limit then
                    tx_error = limit_err or "user.update_failed"
                    logs:write("error", string.format(
                        "[services/grid/unit/attack.lua] Ошибка пересчёта лимита отрядов при аннексии. credit: %d, tx: %d, ty: %d, ошибка: %s",
                            credit, tx, ty, tostring(limit_err)))
                    error(tx_error)
                end

                outcome.annexed = true
            elseif target_user_id == credit then
                if type(target_invader_id) == "number" then
                    local ok_old, old_err = user_set_key(target_invader_id, "captured_territories = MAX(captured_territories - 1, 0)")

                    if not ok_old then
                        tx_error = old_err or "user.update_failed"
                        logs:write("error", string.format(
                            "[services/grid/unit/attack.lua] Ошибка уменьшения счётчика захваченных клеток прежнего захватчика. invader_id: %d, tx: %d, ty: %d, ошибка: %s",
                                target_invader_id, tx, ty, tostring(old_err)))
                        error(tx_error)
                    end

                    local ok_limit, limit_err = squads_bump_limit(target_invader_id)

                    if not ok_limit then
                        tx_error = limit_err or "user.update_failed"
                        logs:write("error", string.format(
                            "[services/grid/unit/attack.lua] Ошибка пересчёта лимита отрядов при возврате клетки. invader_id: %d, tx: %d, ty: %d, ошибка: %s",
                                target_invader_id, tx, ty, tostring(limit_err)))
                        error(tx_error)
                    end
                end

                local ok_invader, invader_err = grid_set_key(tx, ty, "invader_id = NULL")

                if not ok_invader then
                    tx_error = invader_err or "grid.update_failed"
                    logs:write("error", string.format(
                        "[services/grid/unit/attack.lua] Ошибка возврата клетки владельцу. tx: %d, ty: %d, credit: %d, ошибка: %s",
                            tx, ty, credit, tostring(invader_err)))
                    error(tx_error)
                end

                quest_progress_add(user_id, "revolt_cells", 1)
            else
                if type(target_invader_id) == "number" and target_invader_id ~= credit then
                    local ok_old, old_err = user_set_key(target_invader_id, "captured_territories = MAX(captured_territories - 1, 0)")

                    if not ok_old then
                        tx_error = old_err or "user.update_failed"
                        logs:write("error", string.format(
                            "[services/grid/unit/attack.lua] Ошибка уменьшения счётчика захваченных клеток прежнего захватчика. invader_id: %d, tx: %d, ty: %d, ошибка: %s",
                                target_invader_id, tx, ty, tostring(old_err)))
                        error(tx_error)
                    end

                    local ok_old_limit, old_limit_err = squads_bump_limit(target_invader_id)

                    if not ok_old_limit then
                        tx_error = old_limit_err or "user.update_failed"
                        logs:write("error", string.format(
                            "[services/grid/unit/attack.lua] Ошибка пересчёта лимита отрядов прежнего захватчика. invader_id: %d, tx: %d, ty: %d, ошибка: %s",
                                target_invader_id, tx, ty, tostring(old_limit_err)))
                        error(tx_error)
                    end
                end

                local ok_credit, credit_err = user_set_key(credit, "captured_territories = captured_territories + 1")

                if not ok_credit then
                    tx_error = credit_err or "user.update_failed"
                    logs:write("error", string.format(
                        "[services/grid/unit/attack.lua] Ошибка увеличения счётчика захваченных клеток. credit: %d, tx: %d, ty: %d, ошибка: %s",
                            credit, tx, ty, tostring(credit_err)))
                    error(tx_error)
                end

                local ok_credit_limit, credit_limit_err = squads_bump_limit(credit)

                if not ok_credit_limit then
                    tx_error = credit_limit_err or "user.update_failed"
                    logs:write("error", string.format(
                        "[services/grid/unit/attack.lua] Ошибка пересчёта лимита отрядов при захвате. credit: %d, tx: %d, ty: %d, ошибка: %s",
                            credit, tx, ty, tostring(credit_limit_err)))
                    error(tx_error)
                end

                local ok_invader, invader_err = grid_set_key(tx, ty, "invader_id = ?", { credit })

                if not ok_invader then
                    tx_error = invader_err or "grid.update_failed"
                    logs:write("error", string.format(
                        "[services/grid/unit/attack.lua] Ошибка захвата клетки. tx: %d, ty: %d, credit: %d, ошибка: %s",
                            tx, ty, credit, tostring(invader_err)))
                    error(tx_error)
                end

                local target_build, target_build_err = grid_get_key(tx, ty, "build_type, build_level, build_timer", true)

                if not target_build then
                    tx_error = target_build_err or "grid.cell_not_found"
                    logs:write("error", string.format(
                        "[services/grid/unit/attack.lua] Не удалось получить здание целевой клетки. tx: %d, ty: %d, ошибка: %s",
                            tx, ty, tostring(target_build_err)))
                    error(tx_error)
                end

                local plunder, plunder_err = cell_plunder(credit, target_player_id,
                    target_build[1], target_build[2], target_build[3])

                if plunder == nil and plunder_err then
                    tx_error = plunder_err
                    logs:write("error", string.format(
                        "[services/grid/unit/attack.lua] Ошибка захвата хранилища. credit: %d, vassal_id: %d, ошибка: %s",
                            credit, target_player_id, tostring(plunder_err)))
                    error(tx_error)
                end

                if plunder then
                    outcome.plunder = plunder
                end
            end

            local ok_move, move_err = grid_set_key(tx, ty,
                "army_id = ?, army_type = ?, army_count = ?, unit_timer = ?",
                    { user_id, army_type, new_count, unlock_time })

            if not ok_move then
                tx_error = move_err or "unit.move_failed"
                logs:write("error", string.format(
                    "[services/grid/unit/attack.lua] Ошибка перемещения армии при захвате. tx: %d, ty: %d, ошибка: %s",
                        tx, ty, tostring(move_err)))
                error(tx_error)
            end

            local ok_clear, clear_err = grid_set_key(x, y,
                "army_id = NULL, army_type = NULL, army_count = NULL, unit_timer = NULL")

            if not ok_clear then
                tx_error = clear_err or "unit.move_failed"
                logs:write("error", string.format(
                    "[services/grid/unit/attack.lua] Ошибка очистки исходной клетки при захвате. x: %d, y: %d, ошибка: %s",
                        x, y, tostring(clear_err)))
                error(tx_error)
            end

            outcome.captured = true
            outcome.attacker_count = new_count

            clans_progress_add(user_id, "capture", 1)

            if target_player_id ~= nil then
                quest_progress_add(user_id, "capture_cells", 1)
            end

            return
        end

        local build_dmg = stat.build_damage or 0

        if build_dmg > 0 then
            local build = build_get(tx, ty)

            if build and type(build.build_level) == "number" then
                local damage_levels = math.floor(build_dmg * army_count)

                if damage_levels > 0 and build.build_type ~= build_type_id.capital then
                    for _ = 1, damage_levels do
                        local ok_dw, dw_err = build_downgrade(tx, ty)

                        if not ok_dw then
                            tx_error = "build.downgrade_failed"
                            logs:write("error", string.format(
                                "[services/grid/unit/attack.lua] Ошибка разрушения здания. tx: %d, ty: %d, ошибка: %s",
                                    tx, ty, tostring(dw_err)))
                            error(tx_error)
                        end

                        outcome.build_damaged = true

                        local still, still_err = build_get(tx, ty)

                        if not still then
                            if still_err and still_err ~= "build.not_found" then
                                tx_error = still_err
                                logs:write("error", string.format(
                                    "[services/grid/unit/attack.lua] Ошибка проверки здания после разрушения. tx: %d, ty: %d, ошибка: %s",
                                        tx, ty, tostring(still_err)))
                                error(tx_error)
                            end

                            clans_progress_add(user_id, "demolish", 1)
                            quest_progress_add(user_id, "demolish_any", 1)
                            break
                        end
                    end
                end
            end
        end

        if not target_has_army then
            local ok_timer, timer_err = grid_set_key(x, y, "unit_timer = ?", { unlock_time })

            if not ok_timer then
                tx_error = timer_err or "unit.attack_failed"
                logs:write("error", string.format(
                    "[services/grid/unit/attack.lua] Ошибка установки таймера юниту. x: %d, y: %d, ошибка: %s",
                        x, y, tostring(timer_err)))
                error(tx_error)
            end

            return
        end

        local def_stat = unit_stat[target_army_type]

        if type(def_stat) ~= "table" then
            tx_error = "unit.army_type_unknown"
            logs:write("error", string.format(
                "[services/grid/unit/attack.lua] Неизвестный тип армии защитника. tx: %d, ty: %d, army_type: %s",
                    tx, ty, tostring(target_army_type)))
            error(tx_error)
        end

        local target_defense, target_def_err = cell_defense(tx, ty)

        if not target_defense then
            tx_error = target_def_err or "grid.cell_not_found"
            logs:write("error", string.format(
                "[services/grid/unit/attack.lua] Не удалось получить защиту клетки защитника. tx: %d, ty: %d, ошибка: %s",
                    tx, ty, tostring(target_def_err)))
            error(tx_error)
        end

        outcome.defense = target_defense

        local def_hp = def_stat.hp or 1
        local damage = (stat.damage or 0) * army_count - target_defense

        if damage < 0 then
            damage = 0
        end

        local def_new_count = target_army_count

        if damage > 0 then
            def_new_count = damage_count(target_army_count, def_hp, damage)
        end

        clans_progress_add(user_id, "damage", damage)

        if def_new_count <= 0 then
            clans_progress_add(user_id, "destroy_units", target_army_count)
            quest_progress_add_kill(user_id, target_army_type, target_army_count)

            local ok_rm, rm_err = unit_remove(tx, ty)

            if not ok_rm then
                tx_error = "unit.remove_failed"
                logs:write("error", string.format(
                    "[services/grid/unit/attack.lua] Ошибка удаления армии защитника. tx: %d, ty: %d, ошибка: %s",
                        tx, ty, tostring(rm_err)))
                error(tx_error)
            end

            outcome.defender_died = true

            if has_ability(target_army_type, "nuclear_died") then
                local exploded_build, exploded_err = build_get(tx, ty)

                if not exploded_build and exploded_err and exploded_err ~= "build.not_found" then
                    tx_error = exploded_err
                    logs:write("error", string.format(
                        "[services/grid/unit/attack.lua] Ошибка проверки здания при ядерном взрыве защитника. tx: %d, ty: %d, ошибка: %s",
                            tx, ty, tostring(exploded_err)))
                    error(tx_error)
                end

                if exploded_build and exploded_build.build_type == build_type_id.capital then
                    logs:write("info", string.format(
                        "[services/grid/unit/attack.lua] Взрыв юнита не уничтожил клетку с Мерией. tx: %d, ty: %d",
                            tx, ty))
                else
                    local ok_cell, cell_err = grid_remove(tx, ty, user_id)

                    if not ok_cell then
                        tx_error = "grid.cell_remove_failed"
                        logs:write("error", string.format(
                            "[services/grid/unit/attack.lua] Ошибка ядерного взрыва при гибели защитника. tx: %d, ty: %d, ошибка: %s",
                                tx, ty, tostring(cell_err)))
                        error(tx_error)
                    end

                    outcome.cell_removed = true
                    quest_progress_add(user_id, "destroy_cell", 1)
                end
            end

            local ok_timer, timer_err = grid_set_key(x, y, "unit_timer = ?", { unlock_time })

            if not ok_timer then
                tx_error = timer_err or "unit.attack_failed"
                logs:write("error", string.format(
                    "[services/grid/unit/attack.lua] Ошибка установки таймера юниту. x: %d, y: %d, ошибка: %s",
                        x, y, tostring(timer_err)))
                error(tx_error)
            end

            return
        end

        local def_losses = round(target_army_count - def_new_count, 2)

        if def_losses > 0 then
            local ok_loss, loss_err = unit_loss(target_army_id, target_army_type, def_losses)

            if not ok_loss then
                tx_error = "unit.loss_failed"
                logs:write("error", string.format(
                    "[services/grid/unit/attack.lua] Ошибка списания потерь защитника. army_id: %d, army_type: %d, losses: %s, ошибка: %s",
                        target_army_id, target_army_type, tostring(def_losses), tostring(loss_err)))
                error(tx_error)
            end

            clans_progress_add(user_id, "destroy_units", def_losses)
            quest_progress_add_kill(user_id, target_army_type, def_losses)
        end

        local ok_def, def_err = grid_set_key(tx, ty, "army_count = ?", { def_new_count })

        if not ok_def then
            tx_error = def_err or "grid.update_failed"
            logs:write("error", string.format(
                "[services/grid/unit/attack.lua] Ошибка обновления армии защитника. tx: %d, ty: %d, ошибка: %s",
                    tx, ty, tostring(def_err)))
            error(tx_error)
        end

        outcome.defender_count = def_new_count

        local def_distance = def_stat.distance or 0

        if dist_sq <= def_distance * def_distance then
            outcome.counter = true

            local source_defense, source_def_err = cell_defense(x, y)

            if not source_defense then
                tx_error = source_def_err or "grid.cell_not_found"
                logs:write("error", string.format(
                    "[services/grid/unit/attack.lua] Не удалось получить защиту клетки атакующего. x: %d, y: %d, ошибка: %s",
                        x, y, tostring(source_def_err)))
                error(tx_error)
            end

            outcome.counter_defense = source_defense

            local counter_damage = (def_stat.damage or 0) * def_new_count - source_defense

            if counter_damage < 0 then
                counter_damage = 0
            end

            local hp = stat.hp or 1
            local att_new_count = army_count

            if counter_damage > 0 then
                att_new_count = damage_count(army_count, hp, counter_damage)
            end

            clans_progress_add(target_army_id, "damage", counter_damage)

            if att_new_count <= 0 then
                clans_progress_add(target_army_id, "destroy_units", army_count)
                quest_progress_add_kill(target_army_id, army_type, army_count)

                local ok_rm, rm_err = unit_remove(x, y)

                if not ok_rm then
                    tx_error = "unit.remove_failed"
                    logs:write("error", string.format(
                        "[services/grid/unit/attack.lua] Ошибка удаления армии от ответного удара. x: %d, y: %d, ошибка: %s",
                            x, y, tostring(rm_err)))
                    error(tx_error)
                end

                outcome.attacker_died = true

                if has_ability(army_type, "nuclear_died") then
                    local exploded_build, exploded_err = build_get(x, y)

                    if not exploded_build and exploded_err and exploded_err ~= "build.not_found" then
                        tx_error = exploded_err
                        logs:write("error", string.format(
                            "[services/grid/unit/attack.lua] Ошибка проверки здания при ядерном взрыве атакующего. x: %d, y: %d, ошибка: %s",
                                x, y, tostring(exploded_err)))
                        error(tx_error)
                    end

                    if exploded_build and exploded_build.build_type == build_type_id.capital then
                        logs:write("info", string.format(
                            "[services/grid/unit/attack.lua] Взрыв юнита не уничтожил клетку с Мерией. x: %d, y: %d",
                                x, y))
                    else
                        local ok_cell, cell_err = grid_remove(x, y, user_id)

                        if not ok_cell then
                            tx_error = "grid.cell_remove_failed"
                            logs:write("error", string.format(
                                "[services/grid/unit/attack.lua] Ошибка ядерного взрыва при гибели атакующего. x: %d, y: %d, ошибка: %s",
                                    x, y, tostring(cell_err)))
                            error(tx_error)
                        end

                        outcome.source_cell_removed = true
                    end
                end

                return
            end

            local att_losses = round(army_count - att_new_count, 2)

            if att_losses > 0 then
                local ok_loss, loss_err = unit_loss(user_id, army_type, att_losses)

                if not ok_loss then
                    tx_error = "unit.loss_failed"
                    logs:write("error", string.format(
                        "[services/grid/unit/attack.lua] Ошибка списания потерь от ответного удара. user_id: %d, army_type: %d, losses: %s, ошибка: %s",
                            user_id, army_type, tostring(att_losses), tostring(loss_err)))
                    error(tx_error)
                end

                clans_progress_add(target_army_id, "destroy_units", att_losses)
                quest_progress_add_kill(target_army_id, army_type, att_losses)
            end

            local ok_att, att_err = grid_set_key(x, y, "army_count = ?, unit_timer = ?",
                { att_new_count, unlock_time })

            if not ok_att then
                tx_error = att_err or "grid.update_failed"
                logs:write("error", string.format(
                    "[services/grid/unit/attack.lua] Ошибка обновления армии атакующего. x: %d, y: %d, ошибка: %s",
                        x, y, tostring(att_err)))
                error(tx_error)
            end

            outcome.attacker_count = att_new_count
            return
        end

        local ok_timer, timer_err = grid_set_key(x, y, "unit_timer = ?", { unlock_time })

        if not ok_timer then
            tx_error = timer_err or "unit.attack_failed"
            logs:write("error", string.format(
                "[services/grid/unit/attack.lua] Ошибка установки таймера юниту. x: %d, y: %d, ошибка: %s",
                    x, y, tostring(timer_err)))
            error(tx_error)
        end
    end

    local ok, transaction_err = transaction("services/grid/unit/attack.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(transaction_err)

        logs:write("error", string.format(
            "[services/grid/unit/attack.lua] Ошибка атаки. user_id: %d, x: %d, y: %d, tx: %d, ty: %d, ошибка: %s",
                user_id, x, y, tx, ty, message))

        return nil, message
    end

    logs:write("info", string.format(
        "[services/grid/unit/attack.lua] Атака выполнена. user_id: %d, x: %d, y: %d, tx: %d, ty: %d, army_type: %d, вид: %s",
            user_id, x, y, tx, ty, army_type, outcome.attack_kind))

    return true, outcome
end

return attack