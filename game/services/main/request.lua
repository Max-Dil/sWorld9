-- game/services/main/request.lua
local httpc = require("httpc")
local config = require("libs.config")
local logs = require("luhtp.logs")

local DEFAULT_TIMEOUT_MS = 5000
local MAX_RESPONSE_BYTES = 1024 * 1024
local MAX_TOKEN_LENGTH = 256

local get_timeout = function ()
    local timeout_ms = config.get_number("MAIN_SERVER_TIMEOUT_MS")

    if not timeout_ms or timeout_ms < 1 then
        return DEFAULT_TIMEOUT_MS
    end

    return timeout_ms
end

local build_url = function (path)
    local protocol = config.get("MAIN_SERVER_PROTOCOL") or "http"
    local host = config.get("MAIN_SERVER_HOST")
    local port = config.get_number("MAIN_SERVER_PORT")

    if protocol ~= "http" and protocol ~= "https" then
        logs:write("error", string.format(
            "[services/main/request.lua] Не валидный протокол main сервера. protocol: %s",
                tostring(protocol)))
        return nil, "Не валидный протокол main сервера"
    end

    if type(host) ~= "string" or host == "" then
        logs:write("error", string.format(
            "[services/main/request.lua] Не задан MAIN_SERVER_HOST. host: %s",
                tostring(host)))
        return nil, "Не задан адрес main сервера"
    end

    if not port or port < 1 or port > 65535 then
        logs:write("error", string.format(
            "[services/main/request.lua] Не валидный MAIN_SERVER_PORT. port: %s",
                tostring(port)))
        return nil, "Не задан порт main сервера"
    end

    if type(path) ~= "string" or path == "" or path:sub(1, 1) ~= "/" then
        logs:write("error", string.format(
            "[services/main/request.lua] Не валидный путь запроса. path: %s",
                tostring(path)))
        return nil, "Не валидный путь запроса"
    end

    return string.format("%s://%s:%d%s", protocol, host, port, path)
end

local request = function (method, path, token)
    if type(method) ~= "string" or method == "" then
        logs:write("warning", string.format(
            "[services/main/request.lua] Не валидный HTTP метод. method: %s",
                tostring(method)))
        return nil, "Не валидный HTTP метод"
    end

    local url, url_err = build_url(path)

    if not url then
        return nil, url_err
    end

    local headers

    if token ~= nil then
        if type(token) ~= "string" or token == "" or #token > MAX_TOKEN_LENGTH then
            logs:write("warning", string.format(
                "[services/main/request.lua] Не валидный токен сессии. тип: %s",
                    type(token)))
            return nil, "Не валидный токен сессии"
        end

        headers = {Authorization = "Bearer " .. token}
    end

    local timeout_ms = get_timeout()

    local response, err = httpc.request({
        url = url,
        method = method,
        headers = headers,
        timeout_ms = timeout_ms,
        max_body_bytes = MAX_RESPONSE_BYTES
    })

    if not response then
        logs:write("error", string.format(
            "[services/main/request.lua] Ошибка запроса к main серверу. method: %s, path: %s, error: %s",
                method, path, tostring(err)))
        return nil, "Main сервер недоступен"
    end

    return response
end

return request