-- game/services/studio/remove.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local is_id = require("services.studio.is_id")
local audio_purge = require("services.studio.audio.purge")

local remove = function (id)
    if not is_id(id) then
        logs:write("warning", string.format(
            "[services/studio/remove.lua] Некорректный id сценария. id: %s, тип: %s",
                tostring(id), type(id)))
        return nil, "studio.id_invalid"
    end

    local res, err = sqlite:execute("DELETE FROM studio_scenarios WHERE id = ?", id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/studio/remove.lua] Не удалось удалить сценарий. id: %d, ошибка: %s",
                id, tostring(err or sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    if sqlite:changes() == 0 then
        logs:write("warning", string.format(
            "[services/studio/remove.lua] Сценарий для удаления не найден. id: %d",
                id))
        return nil, "studio.scenario_not_found"
    end

    logs:write("info", string.format(
        "[services/studio/remove.lua] Сценарий удалён. id: %d",
            id))

    local purged, purge_err = audio_purge(id)

    if not purged then
        logs:write("warning", string.format(
            "[services/studio/remove.lua] Не удалось удалить звуки сценария. id: %d, ошибка: %s",
                id, tostring(purge_err)))
    end

    return true
end

return remove