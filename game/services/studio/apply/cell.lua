-- game/services/studio/apply/cell.lua
local logs = require("luhtp.logs")
local constants = require("services.studio.constants")
local param = require("services.studio.param")
local color_for = require("services.studio.color")
local scene_get = require("services.studio.scene.get")
local scene_set = require("services.studio.scene.set")
local scene_create = require("services.studio.scene.create")
local scene_copy = require("services.studio.scene.copy")

local apply_cell = function (scene, action, steps)
    local params = action.params
    local name = action.action
    local line = action.line

    local x, x_err = param(params, "x", "int", true, 0, constants.world_size - 1)
    if not x then
        logs:write("warning", string.format(
            "[services/studio/apply/cell.lua] Некорректная координата x. Строка: %d, действие: %s",
                line, name))
        return nil, x_err
    end

    local y, y_err = param(params, "y", "int", true, 0, constants.world_size - 1)
    if not y then
        logs:write("warning", string.format(
            "[services/studio/apply/cell.lua] Некорректная координата y. Строка: %d, действие: %s",
                line, name))
        return nil, y_err
    end

    local cell = scene_get(scene, x, y)

    if name == "cell_create" then
        if cell ~= nil then
            logs:write("warning", string.format(
                "[services/studio/apply/cell.lua] Клетка уже существует. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, "studio.cell_exists"
        end

        local user_id, user_err = param(params, "user_id", "int", true, -1, 2147483647)
        if not user_id then
            logs:write("warning", string.format(
                "[services/studio/apply/cell.lua] Некорректный владелец клетки. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, user_err
        end

        local color, color_err = param(params, "color", "color", false)
        if color_err then
            logs:write("warning", string.format(
                "[services/studio/apply/cell.lua] Некорректный цвет клетки. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, color_err
        end

        local city_name, city_err = param(params, "city_name", "string", false)
        if city_err then
            logs:write("warning", string.format(
                "[services/studio/apply/cell.lua] Некорректное название города. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, city_err
        end

        if city_name ~= nil and #city_name > 64 then
            logs:write("warning", string.format(
                "[services/studio/apply/cell.lua] Слишком длинное название города. Строка: %d, длина: %d",
                    line, #city_name))
            return nil, "studio.param_invalid"
        end

        local wood, wood_err = param(params, "wood", "int", false, 0, 1000000000)
        if wood_err then
            return nil, wood_err
        end

        local stone, stone_err = param(params, "stone", "int", false, 0, 1000000000)
        if stone_err then
            return nil, stone_err
        end

        local iron, iron_err = param(params, "iron", "int", false, 0, 1000000000)
        if iron_err then
            return nil, iron_err
        end

        local gold, gold_err = param(params, "gold", "int", false, 0, 1000000000)
        if gold_err then
            return nil, gold_err
        end

        cell = scene_create(user_id, color or color_for(user_id), city_name)
        cell.x = x
        cell.y = y
        cell.wood = wood or 0
        cell.stone = stone or 0
        cell.iron = iron or 0
        cell.gold = gold or 0

        scene_set(scene, x, y, cell)

        steps[#steps + 1] = {
            at = scene.at,
            kind = "cell_create",
            x = x,
            y = y,
            cell = scene_copy(cell)
        }

        return true
    end

    if name == "cell_remove" then
        if cell == nil then
            logs:write("warning", string.format(
                "[services/studio/apply/cell.lua] Клетка не найдена для удаления. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, "studio.cell_not_found"
        end

        scene.cells[x * 4096 + y] = nil

        steps[#steps + 1] = {
            at = scene.at,
            kind = "cell_remove",
            x = x,
            y = y
        }

        return true
    end

    if name == "cell_owner" then
        if cell == nil then
            logs:write("warning", string.format(
                "[services/studio/apply/cell.lua] Клетка не найдена для смены владельца. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, "studio.cell_not_found"
        end

        local user_id, user_err = param(params, "user_id", "int", true, -1, 2147483647)
        if not user_id then
            logs:write("warning", string.format(
                "[services/studio/apply/cell.lua] Некорректный владелец клетки. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, user_err
        end

        cell.user_id = user_id
        cell.user_color = color_for(user_id)
        cell.invader_id = nil
        cell.invader_color = nil

        steps[#steps + 1] = {
            at = scene.at,
            kind = "cell_owner",
            x = x,
            y = y,
            cell = scene_copy(cell)
        }

        return true
    end

    if name == "cell_capture" then
        if cell == nil then
            logs:write("warning", string.format(
                "[services/studio/apply/cell.lua] Клетка не найдена для захвата. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, "studio.cell_not_found"
        end

        local invader_id, invader_err = param(params, "invader_id", "int", true, -1, 2147483647)
        if not invader_id then
            logs:write("warning", string.format(
                "[services/studio/apply/cell.lua] Некорректный захватчик клетки. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, invader_err
        end

        if invader_id == cell.user_id then
            logs:write("warning", string.format(
                "[services/studio/apply/cell.lua] Захватчик совпадает с владельцем. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, "studio.param_invalid"
        end

        cell.invader_id = invader_id
        cell.invader_color = color_for(invader_id)

        steps[#steps + 1] = {
            at = scene.at,
            kind = "cell_capture",
            x = x,
            y = y,
            cell = scene_copy(cell)
        }

        return true
    end

    if name == "cell_resource" then
        if cell == nil then
            logs:write("warning", string.format(
                "[services/studio/apply/cell.lua] Клетка не найдена для смены ресурсов. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, "studio.cell_not_found"
        end

        local wood, wood_err = param(params, "wood", "int", false, 0, 1000000000)
        if wood_err then
            return nil, wood_err
        end

        local stone, stone_err = param(params, "stone", "int", false, 0, 1000000000)
        if stone_err then
            return nil, stone_err
        end

        local iron, iron_err = param(params, "iron", "int", false, 0, 1000000000)
        if iron_err then
            return nil, iron_err
        end

        local gold, gold_err = param(params, "gold", "int", false, 0, 1000000000)
        if gold_err then
            return nil, gold_err
        end

        if wood ~= nil then cell.wood = wood end
        if stone ~= nil then cell.stone = stone end
        if iron ~= nil then cell.iron = iron end
        if gold ~= nil then cell.gold = gold end

        steps[#steps + 1] = {
            at = scene.at,
            kind = "cell_resource",
            x = x,
            y = y,
            cell = scene_copy(cell)
        }

        return true
    end

    if name == "cell_city" then
        if cell == nil then
            logs:write("warning", string.format(
                "[services/studio/apply/cell.lua] Клетка не найдена для подписи города. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, "studio.cell_not_found"
        end

        local city_name, city_err = param(params, "city_name", "string", true)
        if not city_name then
            logs:write("warning", string.format(
                "[services/studio/apply/cell.lua] Некорректное название города. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, city_err
        end

        if #city_name > 64 then
            logs:write("warning", string.format(
                "[services/studio/apply/cell.lua] Слишком длинное название города. Строка: %d, длина: %d",
                    line, #city_name))
            return nil, "studio.param_invalid"
        end

        if city_name == "" then
            cell.city_name = nil
        else
            cell.city_name = city_name
        end

        steps[#steps + 1] = {
            at = scene.at,
            kind = "cell_city",
            x = x,
            y = y,
            cell = scene_copy(cell)
        }

        return true
    end

    logs:write("error", string.format(
        "[services/studio/apply/cell.lua] Неизвестное действие клеток. Строка: %d, действие: %s",
            line, tostring(name)))
    return nil, "studio.action_unknown"
end

return apply_cell