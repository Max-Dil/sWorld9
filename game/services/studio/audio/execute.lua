-- game/services/studio/audio/execute.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")

local execute = function (command, result_path)
    os.remove(result_path)

    local status = os.execute(command)

    if status == true then
        status = 0
    end

    if status ~= 0 then
        if status == 124 or status == 31744 then
            logs:write("error", string.format(
                "[services/studio/audio/execute.lua] Генерация звука прервана по таймауту. результат: %s, статус: %s",
                    tostring(result_path), tostring(status)))
            return nil, "studio.audio_timeout"
        end

        local failed = io.open(result_path, "rb")

        if failed then
            local failed_text = failed:read("*a")
            failed:close()

            local decoded_failed, failed_data = pcall(cjson.decode, failed_text)

            if decoded_failed and type(failed_data) == "table" and type(failed_data.error) == "string" then
                logs:write("warning", string.format(
                    "[services/studio/audio/execute.lua] Генератор вернул ошибку. результат: %s, ошибка: %s, статус: %s",
                        tostring(result_path), failed_data.error, tostring(status)))
                return nil, failed_data.error
            end
        end

        logs:write("error", string.format(
            "[services/studio/audio/execute.lua] Генератор звука завершился с ошибкой. результат: %s, статус: %s",
                tostring(result_path), tostring(status)))
        return nil, "studio.audio_failed"
    end

    local handle = io.open(result_path, "rb")

    if not handle then
        logs:write("error", string.format(
            "[services/studio/audio/execute.lua] Генератор не создал файл результата. путь: %s",
                tostring(result_path)))
        return nil, "studio.audio_result_missing"
    end

    local text = handle:read("*a")
    handle:close()

    local decoded, data = pcall(cjson.decode, text)

    if not decoded or type(data) ~= "table" then
        logs:write("error", string.format(
            "[services/studio/audio/execute.lua] Не удалось разобрать результат генератора. путь: %s",
                tostring(result_path)))
        return nil, "studio.audio_result_invalid"
    end

    if data.ok ~= true then
        logs:write("warning", string.format(
            "[services/studio/audio/execute.lua] Генератор вернул ошибку. путь: %s, ошибка: %s",
                tostring(result_path), tostring(data.error)))
        return nil, data.error or "studio.audio_failed"
    end

    if type(data.path) ~= "string" then
        logs:write("error", string.format(
            "[services/studio/audio/execute.lua] Генератор не вернул путь файла. путь: %s",
                tostring(result_path)))
        return nil, "studio.audio_result_invalid"
    end

    local probe = io.open(data.path, "rb")

    if not probe then
        logs:write("error", string.format(
            "[services/studio/audio/execute.lua] Файл звука не создан. путь: %s",
                tostring(data.path)))
        return nil, "studio.audio_file_missing"
    end

    probe:close()

    return data
end

return execute