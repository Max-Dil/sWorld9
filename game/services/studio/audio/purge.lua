-- game/services/studio/audio/purge.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local is_id = require("services.studio.is_id")
local dir = require("services.studio.audio.dir")
local quote = require("services.studio.audio.quote")

local purge = function (id)
    if not is_id(id) then
        logs:write("warning", string.format(
            "[services/studio/audio/purge.lua] Некорректный id сценария. id: %s, тип: %s",
                tostring(id), type(id)))
        return nil, "studio.id_invalid"
    end

    local res, err = sqlite:execute("DELETE FROM studio_audio WHERE scenario_id = ?", id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/studio/audio/purge.lua] Не удалось удалить запись звуков. id: %d, ошибка: %s",
                id, tostring(err or sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    local base = dir(id)

    if base then
        local status = os.execute("rm -rf " .. quote(base))

        if status ~= true and status ~= 0 then
            logs:write("warning", string.format(
                "[services/studio/audio/purge.lua] Не удалось удалить файлы звуков. id: %d, путь: %s",
                    id, base))
        end
    end

    logs:write("info", string.format(
        "[services/studio/audio/purge.lua] Звуки сценария удалены. id: %d",
            id))

    return true
end

return purge