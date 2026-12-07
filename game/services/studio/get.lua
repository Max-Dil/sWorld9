-- game/services/studio/get.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local is_id = require("services.studio.is_id")

local get = function (id)
    if not is_id(id) then
        logs:write("warning", string.format(
            "[services/studio/get.lua] Некорректный id сценария. id: %s, тип: %s",
                tostring(id), type(id)))
        return nil, "studio.id_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT s.id, s.name, s.description, s.code, s.created_by, s.created_at, s.updated_at, s.compiled_at,
               a.built_at AS audio_built_at
        FROM studio_scenarios s
        LEFT JOIN studio_audio a ON a.scenario_id = s.id
        WHERE s.id = ?
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/studio/get.lua] Не удалось подготовить запрос сценария. id: %d, ошибка: %s",
                id, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(id)
    local res = stmt:step()

    if res ~= sqlite.ROW then
        logs:write("warning", string.format(
            "[services/studio/get.lua] Сценарий не найден. id: %d, код: %s",
                id, tostring(res)))
        return nil, "studio.scenario_not_found"
    end

    return stmt:get_named_values()
end

return get