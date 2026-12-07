-- game/services/studio/list.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local constants = require("services.studio.constants")

local list = function ()
    local stmt, err = sqlite:prepare([[
        SELECT s.id, s.name, s.description, s.created_by, s.created_at, s.updated_at, s.compiled_at,
               a.built_at AS audio_built_at
        FROM studio_scenarios s
        LEFT JOIN studio_audio a ON a.scenario_id = s.id
        ORDER BY s.updated_at DESC, s.id DESC
        LIMIT ?
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/studio/list.lua] Не удалось подготовить запрос списка сценариев. Ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(constants.max_list)

    local items = {}

    for row in stmt:nrows() do
        items[#items + 1] = {
            id = row.id,
            name = row.name,
            description = row.description,
            created_by = row.created_by,
            created_at = row.created_at,
            updated_at = row.updated_at,
            compiled_at = row.compiled_at,
            audio_built_at = row.audio_built_at
        }
    end

    return items
end

return list