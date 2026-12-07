-- game/services/studio/audio/get.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local cjson = require("cjson")
local is_id = require("services.studio.is_id")

local get = function (id)
    if not is_id(id) then
        logs:write("warning", string.format(
            "[services/studio/audio/get.lua] Некорректный id сценария. id: %s, тип: %s",
                tostring(id), type(id)))
        return nil, "studio.id_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT music, manifest, built_at
        FROM studio_audio
        WHERE scenario_id = ?
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/studio/audio/get.lua] Не удалось подготовить запрос звуков. id: %d, ошибка: %s",
                id, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(id)

    if stmt:step() ~= sqlite.ROW then
        return {
            id = id,
            music = "",
            manifest = nil,
            built_at = nil
        }
    end

    local music = stmt:get_value(0)
    local manifest_text = stmt:get_value(1)
    local built_at = stmt:get_value(2)
    local manifest = nil

    if type(manifest_text) == "string" and manifest_text ~= "" then
        local decoded, data = pcall(cjson.decode, manifest_text)

        if decoded and type(data) == "table" then
            manifest = data
        else
            logs:write("warning", string.format(
                "[services/studio/audio/get.lua] Не удалось разобрать манифест звуков. id: %d",
                    id))
        end
    end

    return {
        id = id,
        music = music or "",
        manifest = manifest,
        built_at = built_at
    }
end

return get