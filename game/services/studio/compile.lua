-- game/services/studio/compile.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local cjson = require("cjson")
local constants = require("services.studio.constants")
local is_id = require("services.studio.is_id")
local parse = require("services.studio.parse")
local apply = require("services.studio.apply")
local scene_init = require("services.studio.scene.init")

local compile = function (id)
    if not is_id(id) then
        logs:write("warning", string.format(
            "[services/studio/compile.lua] Некорректный id сценария. id: %s, тип: %s",
                tostring(id), type(id)))
        return nil, "studio.id_invalid"
    end

    local stmt, err = sqlite:prepare("SELECT id, code FROM studio_scenarios WHERE id = ?")

    if not stmt then
        logs:write("error", string.format(
            "[services/studio/compile.lua] Не удалось подготовить запрос сценария. id: %d, ошибка: %s",
                id, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(id)
    local res = stmt:step()

    if res ~= sqlite.ROW then
        logs:write("warning", string.format(
            "[services/studio/compile.lua] Сценарий не найден. id: %d, код: %s",
                id, tostring(res)))
        return nil, "studio.scenario_not_found"
    end

    local code = stmt:get_value(1)

    local actions, warnings, parse_errors = parse(code)

    if not actions then
        return {
            id = id,
            total = 0,
            duration_ms = 0,
            errors = parse_errors,
            warnings = {},
            compiled = false
        }
    end

    local errors = parse_errors
    local steps = {}
    local scene = scene_init()
    local start = os.clock()

    for i = 1, #actions do
        local action = actions[i]
        local ok, action_err = apply(scene, action, steps)

        if not ok then
            errors[#errors + 1] = { line = action.line, code = action_err, action = action.action }
        end
    end

    local duration_ms = math.floor((os.clock() - start) * 1000)
    local total = #steps

    local compiled = false

    if #errors == 0 then
        local payload = {
            total = total,
            duration = scene.at,
            background = scene.background,
            camera = scene.camera,
            audio = scene.audio,
            steps = steps
        }

        local ok_encode, encoded = pcall(cjson.encode, payload)

        if not ok_encode then
            logs:write("error", string.format(
                "[services/studio/compile.lua] Не удалось сериализовать таймлайн. id: %d, ошибка: %s",
                    id, tostring(encoded)))
            return nil, "studio.encode_failed"
        end

        local save_stmt, save_err = sqlite:prepare("UPDATE studio_scenarios SET compiled = ?, compiled_at = ? WHERE id = ?")

        if not save_stmt then
            logs:write("error", string.format(
                "[services/studio/compile.lua] Не удалось подготовить запрос сохранения таймлайна. id: %d, ошибка: %s",
                    id, tostring(save_err or sqlite:errmsg())))
            return nil, "common.prepare_failed"
        end

        save_stmt:bind_values(encoded, os.time(), id)
        local save_res = save_stmt:step()

        if save_res ~= sqlite.DONE then
            logs:write("error", string.format(
                "[services/studio/compile.lua] Не удалось сохранить таймлайн. id: %d, код: %s, ошибка: %s",
                    id, tostring(save_res), tostring(sqlite:errmsg())))
            return nil, "common.execute_failed"
        end

        compiled = true
    else
        local clear_stmt, clear_err = sqlite:prepare("UPDATE studio_scenarios SET compiled = NULL, compiled_at = NULL WHERE id = ?")

        if not clear_stmt then
            logs:write("error", string.format(
                "[services/studio/compile.lua] Не удалось подготовить запрос сброса таймлайна. id: %d, ошибка: %s",
                    id, tostring(clear_err or sqlite:errmsg())))
        else
            clear_stmt:bind_values(id)
            clear_stmt:step()
        end
    end

    logs:write("info", string.format(
        "[services/studio/compile.lua] Сценарий скомпилирован. id: %d, шагов: %d, длительность: %d мс, ошибок: %d, время компиляции: %d мс",
            id, total, scene.at, #errors, duration_ms))

    return {
        id = id,
        total = total,
        duration = scene.at,
        duration_ms = duration_ms,
        compiled = compiled,
        background = scene.background,
        camera = scene.camera,
        audio = scene.audio,
        errors = errors,
        warnings = warnings,
        steps = steps,
        limit = constants.default_steps_limit
    }
end

return compile