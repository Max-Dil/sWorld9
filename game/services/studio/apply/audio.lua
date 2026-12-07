-- game/services/studio/apply/audio.lua
local logs = require("luhtp.logs")
local constants = require("services.studio.constants")
local param = require("services.studio.param")
local audio_name = require("services.studio.audio.name")

local apply_audio = function (scene, action, steps)
    local params = action.params
    local name = action.action
    local line = action.line

    if name == "sound_create" then
        local id, id_err = param(params, "id", "string", true)
        if not id or not audio_name(id) then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Некорректный id звука. Строка: %d, id: %s",
                    line, tostring(params.id)))
            return nil, id_err or "studio.audio_name_invalid"
        end

        local kind, kind_err = param(params, "kind", "string", true)
        if not kind then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Не передан вид звука. Строка: %d, id: %s",
                    line, id))
            return nil, kind_err
        end

        if constants.sfx_kinds[kind] ~= true then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Неизвестный вид звука. Строка: %d, id: %s, вид: %s",
                    line, id, kind))
            return nil, "studio.sound_kind_unknown"
        end

        if scene.audio.sfx[id] ~= nil then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Звук уже объявлен. Строка: %d, id: %s",
                    line, id))
            return nil, "studio.sound_exists"
        end

        local seed, seed_err = param(params, "seed", "int", false, 0, 2147483647)
        if seed_err then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Некорректный сид звука. Строка: %d, id: %s, значение: %s",
                    line, id, tostring(params.seed)))
            return nil, seed_err
        end

        local ms, ms_err = param(params, "ms", "int", false, constants.min_sfx_ms, constants.max_sfx_ms)
        if ms_err then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Некорректная длительность звука. Строка: %d, id: %s, значение: %s",
                    line, id, tostring(params.ms)))
            return nil, ms_err
        end

        local gain, gain_err = param(params, "gain", "number", false, 0, constants.max_audio_gain)
        if gain_err then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Некорректная громкость звука. Строка: %d, id: %s, значение: %s",
                    line, id, tostring(params.gain)))
            return nil, gain_err
        end

        local count = 0

        for _ in pairs(scene.audio.sfx) do
            count = count + 1
        end

        if count >= constants.max_sfx then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Превышен лимит звуков сценария. Строка: %d, лимит: %d",
                    line, constants.max_sfx))
            return nil, "studio.audio_limit_exceeded"
        end

        scene.audio.sfx[id] = {
            kind = kind,
            seed = seed or 0,
            ms = ms or 0,
            gain = gain or constants.default_sfx_gain
        }

        return true
    end

    if name == "music_create" then
        local id, id_err = param(params, "id", "string", true)
        if not id or not audio_name(id) then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Некорректный id музыки. Строка: %d, id: %s",
                    line, tostring(params.id)))
            return nil, id_err or "studio.audio_name_invalid"
        end

        local preset, preset_err = param(params, "preset", "string", false)
        if preset_err then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Некорректное имя партитуры. Строка: %d, id: %s",
                    line, id))
            return nil, preset_err
        end

        if preset ~= nil and not audio_name(preset) then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Некорректное имя партитуры. Строка: %d, id: %s, партитура: %s",
                    line, id, tostring(preset)))
            return nil, "studio.preset_invalid"
        end

        if scene.audio.music[id] ~= nil then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Музыка уже объявлена. Строка: %d, id: %s",
                    line, id))
            return nil, "studio.music_exists"
        end

        local gain, gain_err = param(params, "gain", "number", false, 0, constants.max_audio_gain)
        if gain_err then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Некорректная громкость музыки. Строка: %d, id: %s, значение: %s",
                    line, id, tostring(params.gain)))
            return nil, gain_err
        end

        local count = 0

        for _ in pairs(scene.audio.music) do
            count = count + 1
        end

        if count >= constants.max_music then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Превышен лимит треков сценария. Строка: %d, лимит: %d",
                    line, constants.max_music))
            return nil, "studio.audio_limit_exceeded"
        end

        scene.audio.music[id] = {
            preset = preset or "",
            gain = gain or constants.default_music_gain
        }

        return true
    end

    if name == "sound" then
        local id, id_err = param(params, "id", "string", true)
        if not id then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Не передан id звука. Строка: %d",
                    line))
            return nil, id_err
        end

        if scene.audio.sfx[id] == nil then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Звук не объявлен. Строка: %d, id: %s",
                    line, id))
            return nil, "studio.sound_unknown"
        end

        local gain, gain_err = param(params, "gain", "number", false, 0, constants.max_audio_gain)
        if gain_err then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Некорректная громкость звука. Строка: %d, id: %s, значение: %s",
                    line, id, tostring(params.gain)))
            return nil, gain_err
        end

        local delay, delay_err = param(params, "delay", "int", false, 0, constants.max_audio_delay_ms)
        if delay_err then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Некорректная задержка звука. Строка: %d, id: %s, значение: %s",
                    line, id, tostring(params.delay)))
            return nil, delay_err
        end

        steps[#steps + 1] = {
            at = scene.at,
            kind = "sound",
            name = id,
            gain = gain or scene.audio.sfx[id].gain,
            delay = delay or 0
        }

        return true
    end

    if name == "music" then
        local id, id_err = param(params, "id", "string", true)
        if not id then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Не передан id музыки. Строка: %d",
                    line))
            return nil, id_err
        end

        if scene.audio.music[id] == nil then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Музыка не объявлена. Строка: %d, id: %s",
                    line, id))
            return nil, "studio.music_unknown"
        end

        local gain, gain_err = param(params, "gain", "number", false, 0, constants.max_audio_gain)
        if gain_err then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Некорректная громкость музыки. Строка: %d, id: %s, значение: %s",
                    line, id, tostring(params.gain)))
            return nil, gain_err
        end

        local fade, fade_err = param(params, "fade", "int", false, 0, constants.max_audio_fade_ms)
        if fade_err then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Некорректное затухание музыки. Строка: %d, id: %s, значение: %s",
                    line, id, tostring(params.fade)))
            return nil, fade_err
        end

        local loop, loop_err = param(params, "loop", "bool", false)
        if loop_err then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Некорректный флаг зацикливания. Строка: %d, id: %s",
                    line, id))
            return nil, loop_err
        end

        steps[#steps + 1] = {
            at = scene.at,
            kind = "music",
            name = id,
            gain = gain or scene.audio.music[id].gain,
            fade = fade or 0,
            loop = loop == true
        }

        return true
    end

    if name == "music_stop" then
        local fade, fade_err = param(params, "fade", "int", false, 0, constants.max_audio_fade_ms)
        if fade_err then
            logs:write("warning", string.format(
                "[services/studio/apply/audio.lua] Некорректное затухание остановки музыки. Строка: %d, значение: %s",
                    line, tostring(params.fade)))
            return nil, fade_err
        end

        steps[#steps + 1] = {
            at = scene.at,
            kind = "music_stop",
            fade = fade or 0
        }

        return true
    end

    logs:write("error", string.format(
        "[services/studio/apply/audio.lua] Неизвестное звуковое действие. Строка: %d, действие: %s",
            line, tostring(name)))
    return nil, "studio.action_unknown"
end

return apply_audio