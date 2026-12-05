-- game/services/main/server/premium.lua
local config = require("libs.config")
local request = require("services.main.request")
local decode_body = require("services.main.session.decode_body")
local logs = require("luhtp.logs")

local premium = function ()
    local secret = config.get("INTERNAL_SECRET")

    if type(secret) ~= "string" or secret == "" then
        logs:write("error",
            "[services/main/server/premium.lua] Не задан INTERNAL_SECRET, проверка премиум сервера невозможна")
        return nil, "server.secret_not_set"
    end

    local server_id = config.get_number("SERVER_ID")

    if not server_id or server_id < 1 or server_id % 1 ~= 0 then
        logs:write("error", string.format(
            "[services/main/server/premium.lua] Не задан SERVER_ID. значение: %s",
                tostring(config.get("SERVER_ID"))))
        return nil, "server.server_id_not_set"
    end

    local response, err = request("GET", "/internal/server/" .. server_id, nil, nil,
        { ["x-internal-token"] = secret })

    if not response then
        logs:write("error", string.format(
            "[services/main/server/premium.lua] Main сервер недоступен. server_id: %d, ошибка: %s",
                server_id, tostring(err)))
        return nil, "main.unavailable"
    end

    if response.status == 404 then
        logs:write("warning", string.format(
            "[services/main/server/premium.lua] Сервер не зарегистрирован в main, премиум не требуется. server_id: %d",
                server_id))
        return false
    end

    if response.status ~= 200 then
        logs:write("error", string.format(
            "[services/main/server/premium.lua] Main сервер не отдал данные сервера. server_id: %d, статус: %s",
                server_id, tostring(response.status)))
        return nil, "main.server_info_failed"
    end

    local data, decode_err = decode_body(response.body)

    if not data then
        return nil, decode_err
    end

    return data.is_premium == true
end

return premium
