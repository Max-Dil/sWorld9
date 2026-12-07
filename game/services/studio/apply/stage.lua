-- game/services/studio/apply/stage.lua
local logs = require("luhtp.logs")
local constants = require("services.studio.constants")
local param = require("services.studio.param")

local apply_stage = function (scene, action, steps)
    local params = action.params
    local name = action.action
    local line = action.line

    if name == "wait" then
        local ms, ms_err = param(params, "ms", "int", false, 0, constants.max_wait_ms)
        if ms_err then
            logs:write("warning", string.format(
                "[services/studio/apply/stage.lua] Некорректная пауза таймлайна. Строка: %d, значение: %s",
                    line, tostring(params.ms)))
            return nil, ms_err
        end

        scene.at = scene.at + (ms or 0)

        return true
    end

    if name == "background" then
        local color, color_err = param(params, "color", "color", true)
        if not color then
            logs:write("warning", string.format(
                "[services/studio/apply/stage.lua] Некорректный цвет фона. Строка: %d",
                    line))
            return nil, color_err
        end

        scene.background = color

        steps[#steps + 1] = {
            at = scene.at,
            kind = "background",
            color = color
        }

        return true
    end

    if name == "clear" then
        scene.cells = {}

        steps[#steps + 1] = {
            at = scene.at,
            kind = "clear"
        }

        return true
    end

    if name == "camera" then
        local x, x_err = param(params, "x", "int", true, 0, constants.world_size - 1)
        if not x then
            logs:write("warning", string.format(
                "[services/studio/apply/stage.lua] Некорректная координата камеры x. Строка: %d",
                    line))
            return nil, x_err
        end

        local y, y_err = param(params, "y", "int", true, 0, constants.world_size - 1)
        if not y then
            logs:write("warning", string.format(
                "[services/studio/apply/stage.lua] Некорректная координата камеры y. Строка: %d",
                    line))
            return nil, y_err
        end

        local zoom, zoom_err = param(params, "zoom", "number", false, constants.min_zoom, constants.max_zoom)
        if zoom_err then
            logs:write("warning", string.format(
                "[services/studio/apply/stage.lua] Некорректный зум камеры. Строка: %d, значение: %s",
                    line, tostring(params.zoom)))
            return nil, zoom_err
        end

        zoom = zoom or scene.camera.zoom

        scene.camera.x = x
        scene.camera.y = y
        scene.camera.zoom = zoom

        steps[#steps + 1] = {
            at = scene.at,
            kind = "camera",
            x = x,
            y = y,
            zoom = zoom
        }

        return true
    end

    if name == "camera_pan" then
        local x, x_err = param(params, "x", "int", true, 0, constants.world_size - 1)
        if not x then
            logs:write("warning", string.format(
                "[services/studio/apply/stage.lua] Некорректная целевая координата камеры x. Строка: %d",
                    line))
            return nil, x_err
        end

        local y, y_err = param(params, "y", "int", true, 0, constants.world_size - 1)
        if not y then
            logs:write("warning", string.format(
                "[services/studio/apply/stage.lua] Некорректная целевая координата камеры y. Строка: %d",
                    line))
            return nil, y_err
        end

        local zoom, zoom_err = param(params, "zoom", "number", false, constants.min_zoom, constants.max_zoom)
        if zoom_err then
            logs:write("warning", string.format(
                "[services/studio/apply/stage.lua] Некорректный зум камеры. Строка: %d, значение: %s",
                    line, tostring(params.zoom)))
            return nil, zoom_err
        end

        local ms, ms_err = param(params, "ms", "int", false, constants.min_camera_pan_ms, constants.max_camera_pan_ms)
        if ms_err then
            logs:write("warning", string.format(
                "[services/studio/apply/stage.lua] Некорректная длительность проезда камеры. Строка: %d, значение: %s",
                    line, tostring(params.ms)))
            return nil, ms_err
        end

        ms = ms or constants.default_camera_pan_ms

        steps[#steps + 1] = {
            at = scene.at,
            kind = "camera_pan",
            from_x = scene.camera.x,
            from_y = scene.camera.y,
            from_zoom = scene.camera.zoom,
            to_x = x,
            to_y = y,
            to_zoom = zoom or scene.camera.zoom,
            ms = ms
        }

        scene.at = scene.at + ms
        scene.camera.x = x
        scene.camera.y = y

        if zoom ~= nil then
            scene.camera.zoom = zoom
        end

        return true
    end

    if name == "effect" then
        local effect_type, type_err = param(params, "type", "string", true)
        if not effect_type then
            logs:write("warning", string.format(
                "[services/studio/apply/stage.lua] Не передан тип эффекта. Строка: %d",
                    line))
            return nil, type_err
        end

        if effect_type ~= "attack" and effect_type ~= "explosion" and effect_type ~= "nuke" and effect_type ~= "spark" then
            logs:write("warning", string.format(
                "[services/studio/apply/stage.lua] Неизвестный тип эффекта. Строка: %d, тип: %s",
                    line, effect_type))
            return nil, "studio.param_invalid"
        end

        local x, x_err = param(params, "x", "int", true, 0, constants.world_size - 1)
        if not x then
            logs:write("warning", string.format(
                "[services/studio/apply/stage.lua] Некорректная координата эффекта x. Строка: %d",
                    line))
            return nil, x_err
        end

        local y, y_err = param(params, "y", "int", true, 0, constants.world_size - 1)
        if not y then
            logs:write("warning", string.format(
                "[services/studio/apply/stage.lua] Некорректная координата эффекта y. Строка: %d",
                    line))
            return nil, y_err
        end

        local tx, tx_err = param(params, "tx", "int", false, 0, constants.world_size - 1)
        if tx_err then
            return nil, tx_err
        end

        local ty, ty_err = param(params, "ty", "int", false, 0, constants.world_size - 1)
        if ty_err then
            return nil, ty_err
        end

        local color, color_err = param(params, "color", "color", false)
        if color_err then
            return nil, color_err
        end

        steps[#steps + 1] = {
            at = scene.at,
            kind = "effect",
            effect = effect_type,
            x = x,
            y = y,
            tx = tx,
            ty = ty,
            color = color,
            ms = constants.effect_ms
        }

        scene.at = scene.at + constants.effect_ms

        return true
    end

    if name == "text" then
        local text, text_err = param(params, "text", "string", true)
        if not text then
            logs:write("warning", string.format(
                "[services/studio/apply/stage.lua] Не передан текст титра. Строка: %d",
                    line))
            return nil, text_err
        end

        if text == "" then
            logs:write("warning", string.format(
                "[services/studio/apply/stage.lua] Пустой текст титра. Строка: %d",
                    line))
            return nil, "studio.param_invalid"
        end

        if #text > constants.max_text_length then
            logs:write("warning", string.format(
                "[services/studio/apply/stage.lua] Слишком длинный текст титра. Строка: %d, длина: %d",
                    line, #text))
            return nil, "studio.param_invalid"
        end

        local ms, ms_err = param(params, "ms", "int", false, constants.min_text_ms, constants.max_text_ms)
        if ms_err then
            logs:write("warning", string.format(
                "[services/studio/apply/stage.lua] Некорректная длительность титра. Строка: %d, значение: %s",
                    line, tostring(params.ms)))
            return nil, ms_err
        end

        local position, position_err = param(params, "pos", "string", false)
        if position_err then
            return nil, position_err
        end

        if position ~= nil and position ~= "top" and position ~= "center" and position ~= "bottom" then
            logs:write("warning", string.format(
                "[services/studio/apply/stage.lua] Некорректное положение титра. Строка: %d, положение: %s",
                    line, tostring(position)))
            return nil, "studio.param_invalid"
        end

        ms = ms or constants.default_text_ms

        steps[#steps + 1] = {
            at = scene.at,
            kind = "text",
            text = text,
            pos = position or "bottom",
            ms = ms
        }

        scene.at = scene.at + ms

        return true
    end

    logs:write("error", string.format(
        "[services/studio/apply/stage.lua] Неизвестное действие сцены. Строка: %d, действие: %s",
            line, tostring(name)))
    return nil, "studio.action_unknown"
end

return apply_stage