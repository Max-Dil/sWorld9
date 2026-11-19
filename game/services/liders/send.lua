-- game/services/liders/send.lua
local cjson = require("cjson")
local config = require("libs.config")
local logs = require("luhtp.logs")
local request = require("services.main.request")

local CHUNK_SIZE = 1000
local MAX_ATTEMPTS = 5

local get_secret = function ()
    local secret = config.get("INTERNAL_SECRET")

    if type(secret) ~= "string" or secret == "" then
        logs:write("error",
            "[services/liders/send.lua] Не задан INTERNAL_SECRET, отправка невозможна")
        return nil, "liders.secret_not_set"
    end

    return secret
end

local get_server_id = function ()
    local server_id = config.get_number("SERVER_ID")

    if not server_id or server_id < 1 or server_id % 1 ~= 0 then
        logs:write("error", string.format(
            "[services/liders/send.lua] Не задан SERVER_ID. значение: %s",
                tostring(config.get("SERVER_ID"))))
        return nil, "liders.server_id_not_set"
    end

    return server_id
end

local post_batch = function (server_id, players, headers)
    local body_ok, body = pcall(cjson.encode, {
        server_id = server_id,
        players = players
    })

    if not body_ok or type(body) ~= "string" then
        logs:write("error", string.format(
            "[services/liders/send.lua] Ошибка кодирования батча. error: %s",
                tostring(body)))
        return false, "liders.encode_failed"
    end

    for attempt = 1, MAX_ATTEMPTS do
        local response, err = request("POST", "/internal/liders/report", nil, body, headers)

        if response and response.status == 200 then
            return true
        end

        local status = response and tostring(response.status) or "unavailable"

        logs:write("warning", string.format(
            "[services/liders/send.lua] Main сервер не принял батч. попытка: %d, статус: %s, error: %s",
                attempt, status, tostring(err)))
    end

    return false, "liders.send_failed"
end

local send = function (players, updated_at)
    local secret, secret_err = get_secret()

    if not secret then
        return nil, secret_err
    end

    local server_id, server_err = get_server_id()

    if not server_id then
        return nil, server_err
    end

    if type(players) ~= "table" or #players == 0 then
        logs:write("info",
            "[services/liders/send.lua] Нет игроков для отправки")
        return 0
    end

    local headers = { ["x-internal-token"] = secret }
    local sent = 0

    for i = 1, #players do
        players[i].updated_at = updated_at
    end

    for from = 1, #players, CHUNK_SIZE do
        local to = math.min(from + CHUNK_SIZE - 1, #players)
        local batch = {}
        local count = 0

        for i = from, to do
            count = count + 1
            batch[count] = players[i]
        end

        local ok, send_err = post_batch(server_id, batch, headers)

        if not ok then
            logs:write("error", string.format(
                "[services/liders/send.lua] Не удалось отправить данные в main после всех попыток. игроки: %d-%d, код: %s",
                    from, to, tostring(send_err)))
            return sent, send_err
        end

        sent = sent + count
    end

    logs:write("info", string.format(
        "[services/liders/send.lua] Данные отправлены в main. server_id: %d, игроков: %d",
            server_id, sent))

    return sent
end

return send