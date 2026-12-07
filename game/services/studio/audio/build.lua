-- game/services/studio/audio/build.lua
local config = require("libs.config")
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local cjson = require("cjson")
local is_id = require("services.studio.is_id")
local dir = require("services.studio.audio.dir")
local ensure_dir = require("services.studio.audio.ensure_dir")
local render_mix = require("services.studio.audio.render_mix")

local building = false

local save_manifest = function (id, manifest)
    local encoded_ok, encoded = pcall(cjson.encode, manifest)

    if not encoded_ok then
        logs:write("error", string.format(
            "[services/studio/audio/build.lua] Не удалось сериализовать манифест звуков. id: %d, ошибка: %s",
                id, tostring(encoded)))
        return nil, "studio.encode_failed"
    end

    local now = os.time()
    local insert_stmt, insert_err = sqlite:prepare([[
        INSERT OR IGNORE INTO studio_audio (scenario_id, music, manifest, built_at, updated_at)
        VALUES (?, NULL, NULL, NULL, ?)
    ]])

    if not insert_stmt then
        logs:write("error", string.format(
            "[services/studio/audio/build.lua] Не удалось подготовить запрос манифеста. id: %d, ошибка: %s",
                id, tostring(insert_err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    insert_stmt:bind_values(id, now)

    if insert_stmt:step() ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/studio/audio/build.lua] Не удалось создать запись манифеста. id: %d, ошибка: %s",
                id, tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    local save_stmt, save_err = sqlite:prepare([[
        UPDATE studio_audio
        SET manifest = ?, built_at = ?, updated_at = ?
        WHERE scenario_id = ?
    ]])

    if not save_stmt then
        logs:write("error", string.format(
            "[services/studio/audio/build.lua] Не удалось подготовить запрос сохранения манифеста. id: %d, ошибка: %s",
                id, tostring(save_err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    save_stmt:bind_values(encoded, now, now, id)

    if save_stmt:step() ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/studio/audio/build.lua] Не удалось сохранить манифест. id: %d, ошибка: %s",
                id, tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    return true
end

local build = function (id)
    if not is_id(id) then
        logs:write("warning", string.format(
            "[services/studio/audio/build.lua] Некорректный id сценария. id: %s, тип: %s",
                tostring(id), type(id)))
        return nil, "studio.id_invalid"
    end

    local enabled = config.get("SOUND_ENABLED")

    if enabled == "false" or enabled == "0" then
        logs:write("warning", string.format(
            "[services/studio/audio/build.lua] Генерация звука отключена конфигурацией. сценарий: %d",
                id))
        return nil, "studio.audio_disabled"
    end

    if building then
        logs:write("warning", string.format(
            "[services/studio/audio/build.lua] Сборка звуков уже идёт. сценарий: %d",
                id))
        return nil, "studio.audio_busy"
    end

    building = true

    local stmt, err = sqlite:prepare("SELECT compiled FROM studio_scenarios WHERE id = ?")

    if not stmt then
        building = false
        logs:write("error", string.format(
            "[services/studio/audio/build.lua] Не удалось подготовить запрос сценария. id: %d, ошибка: %s",
                id, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(id)

    if stmt:step() ~= sqlite.ROW then
        building = false
        logs:write("warning", string.format(
            "[services/studio/audio/build.lua] Сценарий не найден. id: %d",
                id))
        return nil, "studio.scenario_not_found"
    end

    local compiled_text = stmt:get_value(0)

    if compiled_text == nil or compiled_text == "" then
        building = false
        logs:write("warning", string.format(
            "[services/studio/audio/build.lua] Сценарий не собран. id: %d",
                id))
        return nil, "studio.not_compiled"
    end

    local decoded, compiled = pcall(cjson.decode, compiled_text)

    if not decoded or type(compiled) ~= "table" then
        building = false
        logs:write("error", string.format(
            "[services/studio/audio/build.lua] Не удалось разобрать таймлайн. id: %d",
                id))
        return nil, "studio.decode_failed"
    end

    local duration = compiled.duration or 0
    local steps = compiled.steps or {}
    local audio = compiled.audio or {}
    local sfx = audio.sfx or {}
    local music = audio.music or {}
    local base, dir_err = dir(id)

    if not base then
        building = false
        return nil, dir_err
    end

    local created, create_err = ensure_dir(base)

    if not created then
        building = false
        return nil, create_err
    end

    local score_text = nil
    local score_stmt, score_err = sqlite:prepare("SELECT music FROM studio_audio WHERE scenario_id = ?")

    if not score_stmt then
        building = false
        logs:write("error", string.format(
            "[services/studio/audio/build.lua] Не удалось подготовить запрос партитуры. id: %d, ошибка: %s",
                id, tostring(score_err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    score_stmt:bind_values(id)

    if score_stmt:step() == sqlite.ROW then
        score_text = score_stmt:get_value(0)
    end

    local spec = {
        duration_ms = duration,
        sfx = {},
        music = {}
    }

    for index = 1, #steps do
        local step = steps[index]

        if step.kind == "sound" and sfx[step.name] then
            local decl = sfx[step.name]

            spec.sfx[#spec.sfx + 1] = {
                kind = decl.kind,
                seed = decl.seed or 0,
                ms = decl.ms or 0,
                gain = step.gain or decl.gain or 0.9,
                at = step.at + (step.delay or 0)
            }
        end
    end

    local score_path = base .. "/score.json"
    local missing_score = false

    local finish_segment = function (segment, at, fade)
        segment["end"] = at
        segment.out = fade

        if segment["end"] <= segment.at then
            return
        end

        local decl = music[segment.name]

        if not decl then
            return
        end

        local layer = {
            at = segment.at,
            ["end"] = segment["end"],
            gain = segment.gain or decl.gain or 0.7,
            fade = segment.fade or 0,
            out = segment.out or 0,
            loop = segment.loop == true
        }

        if type(decl.preset) == "string" and decl.preset ~= "" then
            layer.preset = decl.preset
        else
            if type(score_text) ~= "string" or score_text == "" then
                logs:write("warning", string.format(
                    "[services/studio/audio/build.lua] У сценария нет партитуры музыки. id: %d, трек: %s",
                        id, tostring(segment.name)))
                missing_score = true
                return
            end

            local handle = io.open(score_path, "wb")

            if not handle then
                logs:write("error", string.format(
                    "[services/studio/audio/build.lua] Не удалось записать партитуру. id: %d",
                        id))
                return
            end

            handle:write(score_text)
            handle:close()
            layer.score_file = score_path
        end

        spec.music[#spec.music + 1] = layer
    end

    local current = nil

    for index = 1, #steps do
        local step = steps[index]

        if step.kind == "music" then
            if current then
                finish_segment(current, step.at, step.fade or 0)
            end

            current = {
                name = step.name,
                at = step.at,
                gain = step.gain,
                fade = step.fade or 0,
                loop = step.loop == true
            }
        elseif step.kind == "music_stop" and current then
            finish_segment(current, step.at, step.fade or 0)
            current = nil
        end
    end

    if current then
        finish_segment(current, duration, 0)
    end

    if missing_score then
        building = false
        return nil, "studio.music_score_missing"
    end

    local manifest = {
        built_at = os.time(),
        duration_ms = duration,
        sfx = #spec.sfx,
        music = #spec.music,
        layers = #spec.sfx + #spec.music
    }

    if manifest.layers > 0 then
        local encoded_ok, encoded_spec = pcall(cjson.encode, spec)

        if not encoded_ok then
            building = false
            logs:write("error", string.format(
                "[services/studio/audio/build.lua] Не удалось сериализовать спецификацию микса. id: %d, ошибка: %s",
                    id, tostring(encoded_spec)))
            return nil, "studio.encode_failed"
        end

        local spec_handle = io.open(base .. "/mix.json", "wb")

        if not spec_handle then
            building = false
            logs:write("error", string.format(
                "[services/studio/audio/build.lua] Не удалось записать спецификацию микса. id: %d",
                    id))
            return nil, "studio.audio_dir_failed"
        end

        spec_handle:write(encoded_spec)
        spec_handle:close()

        local data, render_err = render_mix(id)

        if not data then
            building = false
            return nil, render_err
        end

        manifest.file = data.path:match("[^/\\]+$")
        manifest.format = data.format
        manifest.bytes = data.bytes
        manifest.layers = data.layers or manifest.layers
    end

    local saved, save_err = save_manifest(id, manifest)

    if not saved then
        building = false
        return nil, save_err
    end

    building = false

    logs:write("info", string.format(
        "[services/studio/audio/build.lua] Микс сценария собран. id: %d, эффектов: %d, треков: %d, размер: %d",
            id, manifest.sfx, manifest.music, manifest.bytes or 0))

    return manifest
end

return build