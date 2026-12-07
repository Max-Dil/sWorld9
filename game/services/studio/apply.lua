-- game/services/studio/apply.lua
local logs = require("luhtp.logs")
local apply_cell = require("services.studio.apply.cell")
local apply_build = require("services.studio.apply.build")
local apply_unit = require("services.studio.apply.unit")
local apply_stage = require("services.studio.apply.stage")
local apply_audio = require("services.studio.apply.audio")

local GROUPS = {
    cell_create = "cell",
    cell_remove = "cell",
    cell_owner = "cell",
    cell_capture = "cell",
    cell_resource = "cell",
    cell_city = "cell",
    build_create = "build",
    build_upgrade = "build",
    build_remove = "build",
    unit_create = "unit",
    unit_move = "unit",
    unit_attack = "unit",
    unit_split = "unit",
    unit_remove = "unit",
    sound_create = "audio",
    music_create = "audio",
    sound = "audio",
    music = "audio",
    music_stop = "audio",
    wait = "stage",
    camera = "stage",
    camera_pan = "stage",
    effect = "stage",
    text = "stage",
    background = "stage",
    clear = "stage"
}

local apply = function (scene, action, steps)
    local group = GROUPS[action.action]

    if group == nil then
        logs:write("warning", string.format(
            "[services/studio/apply.lua] Неизвестное действие сценария. Строка: %d, действие: %s",
                action.line, tostring(action.action)))
        return nil, "studio.action_unknown"
    end

    if group == "cell" then
        return apply_cell(scene, action, steps)
    end

    if group == "build" then
        return apply_build(scene, action, steps)
    end

    if group == "unit" then
        return apply_unit(scene, action, steps)
    end

    if group == "audio" then
        return apply_audio(scene, action, steps)
    end

    return apply_stage(scene, action, steps)
end

return apply