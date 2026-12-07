-- game/services/studio/audio/resolve.lua
local logs = require("luhtp.logs")
local is_id = require("services.studio.is_id")
local dir = require("services.studio.audio.dir")

local resolve = function (id, name)
    if not is_id(id) then
        logs:write("warning", string.format(
            "[services/studio/audio/resolve.lua] Некорректный id сценария. id: %s, тип: %s",
                tostring(id), type(id)))
        return nil, "studio.id_invalid"
    end

    local valid = type(name) == "string" and
        (string.match(name, "^[a-z0-9_]+%.wav$") ~= nil or
         string.match(name, "^[a-z0-9_]+%.mp3$") ~= nil)

    if not valid then
        logs:write("warning", string.format(
            "[services/studio/audio/resolve.lua] Некорректное имя файла звука. id: %d, файл: %s",
                id, tostring(name)))
        return nil, "studio.audio_file_invalid"
    end

    local base, dir_err = dir(id)

    if not base then
        return nil, dir_err
    end

    local path = base .. "/" .. name
    local handle = io.open(path, "rb")

    if not handle then
        logs:write("warning", string.format(
            "[services/studio/audio/resolve.lua] Файл звука не найден. id: %d, файл: %s",
                id, name))
        return nil, "studio.audio_file_not_found"
    end

    handle:close()

    return path
end

return resolve