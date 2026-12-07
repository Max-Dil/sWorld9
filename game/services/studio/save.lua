-- game/services/studio/save.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local cjson = require("cjson")
local constants = require("services.studio.constants")
local is_id = require("services.studio.is_id")
local audio_set_music = require("services.studio.audio.set_music")

local save = function (id, name, description, code, created_by, music)
    if type(name) ~= "string" or name == "" or #name > constants.max_name_length then
        logs:write("warning", string.format(
            "[services/studio/save.lua] Некорректное название сценария. длина: %s, тип: %s",
                type(name) == "string" and #name or "?", type(name)))
        return nil, "studio.name_invalid"
    end

    if type(description) ~= "string" or #description > constants.max_description_length then
        logs:write("warning", string.format(
            "[services/studio/save.lua] Некорректное описание сценария. длина: %s, тип: %s",
                type(description) == "string" and #description or "?", type(description)))
        return nil, "studio.description_invalid"
    end

    if type(code) ~= "string" or code == "" then
        logs:write("warning", string.format(
            "[services/studio/save.lua] Некорректный код сценария. тип: %s, длина: %s",
                type(code), type(code) == "string" and #code or "?"))
        return nil, "studio.code_invalid"
    end

    if #code > constants.max_code_bytes then
        logs:write("warning", string.format(
            "[services/studio/save.lua] Код сценария превышает лимит. размер: %d, лимит: %d",
                #code, constants.max_code_bytes))
        return nil, "studio.limit_exceeded"
    end

    if type(created_by) ~= "number" or created_by % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/studio/save.lua] Некорректный автор сценария. created_by: %s, тип: %s",
                tostring(created_by), type(created_by)))
        return nil, "studio.author_invalid"
    end

    if music ~= nil then
        if type(music) ~= "string" then
            logs:write("warning", string.format(
                "[services/studio/save.lua] Партитура музыки должна быть строкой. тип: %s",
                    type(music)))
            return nil, "studio.music_invalid"
        end

        if #music > constants.max_music_score_bytes then
            logs:write("warning", string.format(
                "[services/studio/save.lua] Партитура музыки превышает лимит. размер: %d, лимит: %d",
                    #music, constants.max_music_score_bytes))
            return nil, "studio.limit_exceeded"
        end

        if music ~= "" then
            local decoded, score = pcall(cjson.decode, music)

            if not decoded or type(score) ~= "table" then
                logs:write("warning", string.format(
                    "[services/studio/save.lua] Не удалось разобрать партитуру музыки. размер: %d",
                        #music))
                return nil, "studio.music_invalid"
            end
        end
    end

    local now = os.time()

    if id == nil then
        local stmt, err = sqlite:prepare([[
            INSERT INTO studio_scenarios (name, description, code, compiled, compiled_at, created_by, created_at, updated_at)
            VALUES (?, ?, ?, NULL, NULL, ?, ?, ?)
        ]])

        if not stmt then
            logs:write("error", string.format(
                "[services/studio/save.lua] Не удалось подготовить запрос создания сценария. ошибка: %s",
                    tostring(err or sqlite:errmsg())))
            return nil, "common.prepare_failed"
        end

        stmt:bind_values(name, description, code, created_by, now, now)
        local res = stmt:step()

        if res ~= sqlite.DONE then
            logs:write("error", string.format(
                "[services/studio/save.lua] Не удалось создать сценарий. код: %s, ошибка: %s",
                    tostring(res), tostring(sqlite:errmsg())))
            return nil, "common.execute_failed"
        end

        local new_id = sqlite.db:last_insert_rowid()

        if type(new_id) ~= "number" then
            logs:write("error", "[services/studio/save.lua] Не удалось получить id созданного сценария")
            return nil, "common.execute_failed"
        end

        logs:write("info", string.format(
            "[services/studio/save.lua] Сценарий создан. id: %d, автор: %d, название: '%s'",
                new_id, created_by, name))

        if music ~= nil then
            local saved, music_err = audio_set_music(new_id, music)

            if not saved then
                logs:write("error", string.format(
                    "[services/studio/save.lua] Не удалось сохранить партитуру сценария. id: %d, ошибка: %s",
                        new_id, tostring(music_err)))
                return nil, music_err
            end
        end

        return { id = new_id, created = true }
    end

    if not is_id(id) then
        logs:write("warning", string.format(
            "[services/studio/save.lua] Некорректный id сценария. id: %s, тип: %s",
                tostring(id), type(id)))
        return nil, "studio.id_invalid"
    end

    local check_stmt, check_err = sqlite:prepare("SELECT code FROM studio_scenarios WHERE id = ?")

    if not check_stmt then
        logs:write("error", string.format(
            "[services/studio/save.lua] Не удалось подготовить запрос проверки сценария. id: %d, ошибка: %s",
                id, tostring(check_err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    check_stmt:bind_values(id)

    if check_stmt:step() ~= sqlite.ROW then
        logs:write("warning", string.format(
            "[services/studio/save.lua] Сценарий для обновления не найден. id: %d",
                id))
        return nil, "studio.scenario_not_found"
    end

    local old_code = check_stmt:get_value(0)
    local stmt, err

    if old_code == code then
        stmt, err = sqlite:prepare([[
            UPDATE studio_scenarios
            SET name = ?, description = ?, updated_at = ?
            WHERE id = ?
        ]])
    else
        stmt, err = sqlite:prepare([[
            UPDATE studio_scenarios
            SET name = ?, description = ?, code = ?, compiled = NULL, compiled_at = NULL, updated_at = ?
            WHERE id = ?
        ]])
    end

    if not stmt then
        logs:write("error", string.format(
            "[services/studio/save.lua] Не удалось подготовить запрос обновления сценария. id: %d, ошибка: %s",
                id, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    if old_code == code then
        stmt:bind_values(name, description, now, id)
    else
        stmt:bind_values(name, description, code, now, id)
    end

    local res = stmt:step()

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/studio/save.lua] Не удалось обновить сценарий. id: %d, код: %s, ошибка: %s",
                id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    logs:write("info", string.format(
        "[services/studio/save.lua] Сценарий обновлён. id: %d, автор: %d, название: '%s'",
            id, created_by, name))

    if music ~= nil then
        local saved, music_err = audio_set_music(id, music)

        if not saved then
            logs:write("error", string.format(
                "[services/studio/save.lua] Не удалось сохранить партитуру сценария. id: %d, ошибка: %s",
                    id, tostring(music_err)))
            return nil, music_err
        end
    end

    return { id = id, created = false }
end

return save