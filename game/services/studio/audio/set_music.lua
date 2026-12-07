-- game/services/studio/audio/set_music.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local constants = require("services.studio.constants")
local is_id = require("services.studio.is_id")

local set_music = function (id, text)
    if not is_id(id) then
        logs:write("warning", string.format(
            "[services/studio/audio/set_music.lua] Некорректный id сценария. id: %s, тип: %s",
                tostring(id), type(id)))
        return nil, "studio.id_invalid"
    end

    if text ~= nil and type(text) ~= "string" then
        logs:write("warning", string.format(
            "[services/studio/audio/set_music.lua] Партитура должна быть строкой. id: %d, тип: %s",
                id, type(text)))
        return nil, "studio.music_invalid"
    end

    if type(text) == "string" and #text > constants.max_music_score_bytes then
        logs:write("warning", string.format(
            "[services/studio/audio/set_music.lua] Партитура превышает лимит. id: %d, размер: %d, лимит: %d",
                id, #text, constants.max_music_score_bytes))
        return nil, "studio.limit_exceeded"
    end

    if text == nil then
        text = ""
    end

    local now = os.time()
    local insert_stmt, insert_err = sqlite:prepare([[
        INSERT OR IGNORE INTO studio_audio (scenario_id, music, manifest, built_at, updated_at)
        VALUES (?, NULL, NULL, NULL, ?)
    ]])

    if not insert_stmt then
        logs:write("error", string.format(
            "[services/studio/audio/set_music.lua] Не удалось подготовить запрос партитуры. id: %d, ошибка: %s",
                id, tostring(insert_err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    insert_stmt:bind_values(id, now)

    if insert_stmt:step() ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/studio/audio/set_music.lua] Не удалось создать запись партитуры. id: %d, ошибка: %s",
                id, tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    local update_stmt, update_err = sqlite:prepare("UPDATE studio_audio SET music = ?, updated_at = ? WHERE scenario_id = ?")

    if not update_stmt then
        logs:write("error", string.format(
            "[services/studio/audio/set_music.lua] Не удалось подготовить запрос обновления партитуры. id: %d, ошибка: %s",
                id, tostring(update_err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    update_stmt:bind_values(text, now, id)

    if update_stmt:step() ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/studio/audio/set_music.lua] Не удалось сохранить партитуру. id: %d, ошибка: %s",
                id, tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    return true
end

return set_music