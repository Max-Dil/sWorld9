-- game/services/studio/audio/render_mix.lua
local config = require("libs.config")
local logs = require("luhtp.logs")
local dir = require("services.studio.audio.dir")
local quote = require("services.studio.audio.quote")
local execute = require("services.studio.audio.execute")

local render_mix = function (id)
    local base, dir_err = dir(id)

    if not base then
        return nil, dir_err
    end

    local python = config.get("SOUND_PYTHON") or "python3"
    local cli = config.get("SOUND_CLI") or "../sound/cli.py"
    local timeout = config.get_number("SOUND_TIMEOUT_SEC") or 180
    local spec_path = base .. "/mix.json"
    local out_path = base .. "/mix.wav"
    local result_path = base .. "/mix.result.json"
    local log_path = base .. "/mix.log"
    local prefix = ""

    if timeout > 0 then
        prefix = string.format("timeout %d ", timeout)
    end

    local command = string.format("%s%s %s mix --spec %s --out %s --gain 1 --result %s > %s 2>&1",
        prefix, quote(python), quote(cli), quote(spec_path), quote(out_path), quote(result_path), quote(log_path))

    local data, err = execute(command, result_path)

    if not data then
        logs:write("warning", string.format(
            "[services/studio/audio/render_mix.lua] Микс сценария не собран. сценарий: %d, ошибка: %s",
                id, tostring(err)))
        return nil, err
    end

    return data
end

return render_mix