-- game/services/studio/apply/build.lua
local logs = require("luhtp.logs")
local constants = require("services.studio.constants")
local param = require("services.studio.param")
local scene_get = require("services.studio.scene.get")
local scene_copy = require("services.studio.scene.copy")
local type_id = require("states.build.type_id")
local id_type = require("states.build.id_type")
local price = require("states.build.price")

local apply_build = function (scene, action, steps)
    local params = action.params
    local name = action.action
    local line = action.line

    local x, x_err = param(params, "x", "int", true, 0, constants.world_size - 1)
    if not x then
        logs:write("warning", string.format(
            "[services/studio/apply/build.lua] Некорректная координата x. Строка: %d, действие: %s",
                line, name))
        return nil, x_err
    end

    local y, y_err = param(params, "y", "int", true, 0, constants.world_size - 1)
    if not y then
        logs:write("warning", string.format(
            "[services/studio/apply/build.lua] Некорректная координата y. Строка: %d, действие: %s",
                line, name))
        return nil, y_err
    end

    local cell = scene_get(scene, x, y)

    if cell == nil then
        logs:write("warning", string.format(
            "[services/studio/apply/build.lua] Клетка не найдена. Строка: %d, действие: %s, x: %d, y: %d",
                line, name, x, y))
        return nil, "studio.cell_not_found"
    end

    if name == "build_remove" then
        if cell.build_type == nil then
            logs:write("warning", string.format(
                "[services/studio/apply/build.lua] На клетке нет здания. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, "studio.build_not_found"
        end

        cell.build_type = nil
        cell.build_level = nil
        cell.build_timer_ms = nil

        steps[#steps + 1] = {
            at = scene.at,
            kind = "build_remove",
            x = x,
            y = y,
            cell = scene_copy(cell)
        }

        return true
    end

    local raw_type = params.type

    if raw_type == nil then
        logs:write("warning", string.format(
            "[services/studio/apply/build.lua] Не передан тип здания. Строка: %d, x: %d, y: %d",
                line, x, y))
        return nil, "studio.param_missing"
    end

    local build_type = nil

    if type(raw_type) == "number" then
        if id_type[raw_type] ~= nil then
            build_type = raw_type
        end
    elseif type(raw_type) == "string" then
        build_type = type_id[raw_type]
    end

    if build_type == nil then
        logs:write("warning", string.format(
            "[services/studio/apply/build.lua] Неизвестный тип здания. Строка: %d, тип: %s",
                line, tostring(raw_type)))
        return nil, "studio.build_type_unknown"
    end

    local levels = price[build_type]
    local max_level = levels ~= nil and #levels or 1

    local level, level_err = param(params, "level", "int", false, 1, max_level)
    if level_err then
        logs:write("warning", string.format(
            "[services/studio/apply/build.lua] Некорректный уровень здания. Строка: %d, тип: %d, максимум: %d",
                line, build_type, max_level))
        return nil, "studio.level_invalid"
    end

    if name == "build_create" then
        if cell.build_type ~= nil then
            logs:write("warning", string.format(
                "[services/studio/apply/build.lua] На клетке уже есть здание. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, "studio.build_exists"
        end

        local timer_ms, timer_err = param(params, "timer_ms", "int", false, 0, constants.max_wait_ms)
        if timer_err then
            logs:write("warning", string.format(
                "[services/studio/apply/build.lua] Некорректная длительность стройки. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, timer_err
        end

        cell.build_type = build_type
        cell.build_level = level or constants.default_build_level

        if timer_ms ~= nil and timer_ms > 0 then
            cell.build_timer_ms = timer_ms

            steps[#steps + 1] = {
                at = scene.at,
                kind = "build_create",
                x = x,
                y = y,
                timer_ms = timer_ms,
                cell = scene_copy(cell)
            }

            scene.at = scene.at + timer_ms
            cell.build_timer_ms = nil

            steps[#steps + 1] = {
                at = scene.at,
                kind = "build_ready",
                x = x,
                y = y,
                cell = scene_copy(cell)
            }

            return true
        end

        steps[#steps + 1] = {
            at = scene.at,
            kind = "build_create",
            x = x,
            y = y,
            cell = scene_copy(cell)
        }

        return true
    end

    if name == "build_upgrade" then
        if cell.build_type == nil then
            logs:write("warning", string.format(
                "[services/studio/apply/build.lua] На клетке нет здания для улучшения. Строка: %d, x: %d, y: %d",
                    line, x, y))
            return nil, "studio.build_not_found"
        end

        if cell.build_type ~= build_type then
            logs:write("warning", string.format(
                "[services/studio/apply/build.lua] Тип здания не совпадает с указанным. Строка: %d, x: %d, y: %d, текущий: %d, указанный: %d",
                    line, x, y, cell.build_type, build_type))
            return nil, "studio.build_type_unknown"
        end

        local next_level = level or ((cell.build_level or 0) + 1)

        if next_level > max_level then
            logs:write("warning", string.format(
                "[services/studio/apply/build.lua] Уровень здания больше максимума. Строка: %d, тип: %d, уровень: %d, максимум: %d",
                    line, build_type, next_level, max_level))
            return nil, "studio.level_invalid"
        end

        cell.build_level = next_level

        steps[#steps + 1] = {
            at = scene.at,
            kind = "build_upgrade",
            x = x,
            y = y,
            cell = scene_copy(cell)
        }

        return true
    end

    logs:write("error", string.format(
        "[services/studio/apply/build.lua] Неизвестное действие зданий. Строка: %d, действие: %s",
            line, tostring(name)))
    return nil, "studio.action_unknown"
end

return apply_build