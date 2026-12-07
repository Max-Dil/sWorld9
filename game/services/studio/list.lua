-- game/services/studio/list.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local constants = require("services.studio.constants")

local list = function ()
    local stmt, err = sqlite:prepare([[
        SELECT id, name, description, created_by, created_at, updated_at, compiled_at
        FROM studio_scenarios
        ORDER BY updated_at DESC, id DESC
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
            compiled_at = row.compiled_at
        }
    end

    return items
end

return list