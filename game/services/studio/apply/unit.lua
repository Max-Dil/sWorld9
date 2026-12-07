-- game/services/studio/apply/unit.lua
local logs = require("luhtp.logs")
local constants = require("services.studio.constants")
local param = require("services.studio.param")
local color_for = require("services.studio.color")
local scene_get = require("services.studio.scene.get")
local scene_set = require("services.studio.scene.set")
local scene_create = require("services.studio.scene.create")
local scene_copy = require("services.studio.scene.copy")
local free_neighbor = require("services.studio.scene.free_neighbor")
local type_id = require("states.unit.type_id")
local id_type = require("states.unit.id_type")

local apply_unit = function (scene, action, steps)
    local params = action.params
    local name = action.action
    local line = action.line

    local x, x_err = param(params, "x", "int", true, 0, constants.world_size - 1)
    if not x then
        logs:write("warning", string.format(
            "[services/studio/apply/unit.lua] Некорректная координата x. Строка: %d, действие: %s",
                line, name))
        return nil, x_err
    end

    local y, y_err = param(params, "y", "int", true, 0, constants.world_size - 1)
    if not y then
        logs:write("warning", string.format(
            "[services/studio/apply/unit.lua] Некорректная координата y. Строка: %d, действие: %s",
                line, name))
        return nil, y_err
    end

    local cell = scene_get(scene, x, y)

    if name == "unit_create" then
        local raw_type = params.type

        if raw_type == nil then
            logs:write("warning", string.format(
                "[services/studio/apply/unit.lua] Не передан тип отряда. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, "studio.param_missing"
        end

        local unit_type = nil

        if type(raw_type) == "number" then
            if id_type[raw_type] ~= nil then
                unit_type = raw_type
            end
        elseif type(raw_type) == "string" then
            unit_type = type_id[raw_type]
        end

        if unit_type == nil then
            logs:write("warning", string.format(
                "[services/studio/apply/unit.lua] Неизвестный тип отряда. Строка: %d, тип: %s",
                    line, tostring(raw_type)))
            return nil, "studio.unit_type_unknown"
        end

        local count, count_err = param(params, "count", "int", true, 1, constants.max_unit_count)
        if not count then
            logs:write("warning", string.format(
                "[services/studio/apply/unit.lua] Некорректное количество юнитов. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, count_err
        end

        local user_id, user_err = param(params, "user_id", "int", false, -1, 2147483647)
        if user_err then
            logs:write("warning", string.format(
                "[services/studio/apply/unit.lua] Некорректный владелец отряда. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, user_err
        end

        if cell == nil then
            logs:write("warning", string.format(
                "[services/studio/apply/unit.lua] Клетка не найдена для отряда. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, "studio.cell_not_found"
        end

        if user_id == nil then
            user_id = cell.user_id
        end

        cell.army_id = user_id
        cell.army_type = unit_type
        cell.army_count = count
        cell.army_color = color_for(user_id)
        cell.unit_timer = nil

        steps[#steps + 1] = {
            at = scene.at,
            kind = "unit_create",
            x = x,
            y = y,
            cell = scene_copy(cell)
        }

        return true
    end

    if name == "unit_remove" then
        if cell == nil or cell.army_type == nil then
            logs:write("warning", string.format(
                "[services/studio/apply/unit.lua] Отряд не найден для удаления. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, "studio.unit_not_found"
        end

        cell.army_id = nil
        cell.army_type = nil
        cell.army_count = nil
        cell.army_color = nil
        cell.unit_timer = nil

        steps[#steps + 1] = {
            at = scene.at,
            kind = "unit_remove",
            x = x,
            y = y,
            cell = scene_copy(cell)
        }

        return true
    end

    if name == "unit_move" then
        if cell == nil or cell.army_type == nil then
            logs:write("warning", string.format(
                "[services/studio/apply/unit.lua] Отряд не найден для перемещения. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, "studio.unit_not_found"
        end

        local tx, tx_err = param(params, "tx", "int", true, 0, constants.world_size - 1)
        if not tx then
            logs:write("warning", string.format(
                "[services/studio/apply/unit.lua] Некорректная целевая координата tx. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, tx_err
        end

        local ty, ty_err = param(params, "ty", "int", true, 0, constants.world_size - 1)
        if not ty then
            logs:write("warning", string.format(
                "[services/studio/apply/unit.lua] Некорректная целевая координата ty. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, ty_err
        end

        if tx == x and ty == y then
            logs:write("warning", string.format(
                "[services/studio/apply/unit.lua] Перемещение в ту же клетку. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, "studio.param_invalid"
        end

        local ms, ms_err = param(params, "ms", "int", false, constants.min_move_ms, constants.max_move_ms)
        if ms_err then
            logs:write("warning", string.format(
                "[services/studio/apply/unit.lua] Некорректная длительность перемещения. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, ms_err
        end

        ms = ms or constants.default_move_ms

        local target = scene_get(scene, tx, ty)
        local target_created = false

        if target == nil then
            target = scene_create(cell.army_id, color_for(cell.army_id), nil)
            target.x = tx
            target.y = ty
            scene_set(scene, tx, ty, target)
            target_created = true
        end

        target.army_id = cell.army_id
        target.army_type = cell.army_type
        target.army_count = cell.army_count
        target.army_color = cell.army_color
        target.unit_timer = nil

        cell.army_id = nil
        cell.army_type = nil
        cell.army_count = nil
        cell.army_color = nil
        cell.unit_timer = nil

        steps[#steps + 1] = {
            at = scene.at,
            kind = "unit_move",
            from_x = x,
            from_y = y,
            to_x = tx,
            to_y = ty,
            ms = ms,
            target_created = target_created,
            source = scene_copy(cell),
            target = scene_copy(target)
        }

        scene.at = scene.at + ms

        return true
    end

    if name == "unit_attack" then
        if cell == nil or cell.army_type == nil then
            logs:write("warning", string.format(
                "[services/studio/apply/unit.lua] Отряд не найден для атаки. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, "studio.unit_not_found"
        end

        local tx, tx_err = param(params, "tx", "int", true, 0, constants.world_size - 1)
        if not tx then
            logs:write("warning", string.format(
                "[services/studio/apply/unit.lua] Некорректная целевая координата tx. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, tx_err
        end

        local ty, ty_err = param(params, "ty", "int", true, 0, constants.world_size - 1)
        if not ty then
            logs:write("warning", string.format(
                "[services/studio/apply/unit.lua] Некорректная целевая координата ty. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, ty_err
        end

        local counter, counter_err = param(params, "counter", "bool", false)
        if counter_err then
            logs:write("warning", string.format(
                "[services/studio/apply/unit.lua] Некорректный флаг ответного удара. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, counter_err
        end

        local explosion, explosion_err = param(params, "explosion", "bool", false)
        if explosion_err then
            logs:write("warning", string.format(
                "[services/studio/apply/unit.lua] Некорректный флаг взрыва. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, explosion_err
        end

        steps[#steps + 1] = {
            at = scene.at,
            kind = "unit_attack",
            from_x = x,
            from_y = y,
            to_x = tx,
            to_y = ty,
            counter = counter == true,
            explosion = explosion == true,
            ms = constants.attack_ms
        }

        scene.at = scene.at + constants.attack_ms

        return true
    end

    if name == "unit_split" then
        if cell == nil or cell.army_type == nil then
            logs:write("warning", string.format(
                "[services/studio/apply/unit.lua] Отряд не найден для разделения. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, "studio.unit_not_found"
        end

        local amount, amount_err = param(params, "amount", "int", true, 1, constants.max_unit_count)
        if not amount then
            logs:write("warning", string.format(
                "[services/studio/apply/unit.lua] Некорректное количество для разделения. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, amount_err
        end

        if amount >= cell.army_count then
            logs:write("warning", string.format(
                "[services/studio/apply/unit.lua] Нельзя отделить всё или больше. Строка: %d, x: %d, y: %d, в отряде: %d, отделяем: %d",
                    line, x, y, cell.army_count, amount))
            return nil, "studio.param_invalid"
        end

        local tx, tx_err = param(params, "tx", "int", false, 0, constants.world_size - 1)
        if tx_err then
            return nil, tx_err
        end

        local ty, ty_err = param(params, "ty", "int", false, 0, constants.world_size - 1)
        if ty_err then
            return nil, ty_err
        end

        if tx == nil or ty == nil then
            tx, ty = free_neighbor(scene, x, y)

            if tx == nil then
                logs:write("warning", string.format(
                    "[services/studio/apply/unit.lua] Нет свободной соседней клетки. Строка: %d, x: %d, y: %d",
                        line, x, y))
                return nil, "studio.no_free_neighbor"
            end
        end

        local target = scene_get(scene, tx, ty)

        if target == nil then
            target = scene_create(cell.army_id, color_for(cell.army_id), nil)
            target.x = tx
            target.y = ty
            scene_set(scene, tx, ty, target)
        end

        cell.army_count = cell.army_count - amount

        target.army_id = cell.army_id
        target.army_type = cell.army_type
        target.army_count = amount
        target.army_color = cell.army_color
        target.unit_timer = nil

        steps[#steps + 1] = {
            at = scene.at,
            kind = "unit_split",
            from_x = x,
            from_y = y,
            to_x = tx,
            to_y = ty,
            amount = amount,
            cell = scene_copy(cell),
            target = scene_copy(target)
        }

        return true
    end

    logs:write("error", string.format(
        "[services/studio/apply/unit.lua] Неизвестное действие отрядов. Строка: %d, действие: %s",
            line, tostring(name)))
    return nil, "studio.action_unknown"
end

return apply_unit