-- game/services/main/request.lua
local httpc = require("httpc")
local config = require("libs.config")
local logs = require("luhtp.logs")

local DEFAULT_TIMEOUT_MS = 5000
local MAX_RESPONSE_BYTES = 1024 * 1024
local MAX_TOKEN_LENGTH = 43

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
        return nil, "main.protocol_invalid"
    end

    if type(host) ~= "string" or host == "" then
        logs:write("error", string.format(
            "[services/main/request.lua] Не задан MAIN_SERVER_HOST. host: %s",
                tostring(host)))
        return nil, "main.host_not_set"
    end

    if not port or port < 1 or port > 65535 then
        logs:write("error", string.format(
            "[services/main/request.lua] Не валидный MAIN_SERVER_PORT. port: %s",
                tostring(port)))
        return nil, "main.port_not_set"
    end

    if type(path) ~= "string" or path == "" or path:sub(1, 1) ~= "/" then
        logs:write("error", string.format(
            "[services/main/request.lua] Не валидный путь запроса. path: %s",
                tostring(path)))
        return nil, "main.path_invalid"
    end

    return string.format("%s://%s:%d%s", protocol, host, port, path)
end

local request = function (method, path, token, body, extra_headers)
    if type(method) ~= "string" or method == "" then
        logs:write("warning", string.format(
            "[services/main/request.lua] Не валидный HTTP метод. method: %s",
                tostring(method)))
        return nil, "main.method_invalid"
    end

    local url, url_err = build_url(path)

    if not url then
        return nil, url_err
    end

    if body ~= nil and type(body) ~= "string" then
        logs:write("warning", string.format(
            "[services/main/request.lua] Не валидное тело запроса. тип: %s",
                type(body)))
        return nil, "main.body_invalid"
    end

    if extra_headers ~= nil and type(extra_headers) ~= "table" then
        logs:write("warning", string.format(
            "[services/main/request.lua] Не валидные дополнительные заголовки. тип: %s",
                type(extra_headers)))
        return nil, "main.headers_invalid"
    end

    local headers

    if token ~= nil then
        if type(token) ~= "string" or token == "" or #token > MAX_TOKEN_LENGTH then
            logs:write("warning", string.format(
                "[services/main/request.lua] Не валидный токен сессии. тип: %s",
                    type(token)))
            return nil, "main.token_invalid"
        end

        headers = {Authorization = "Bearer " .. token}
    end

    if extra_headers ~= nil then
        headers = headers or {}
        for name, value in pairs(extra_headers) do
            headers[name] = value
        end
    end

    if body ~= nil then
        headers = headers or {}
        headers["Content-Type"] = "application/json"
    end

    local timeout_ms = get_timeout()

    local response, err = httpc.request({
        url = url,
        method = method,
        headers = headers,
        body = body,
        timeout_ms = timeout_ms,
        max_body_bytes = MAX_RESPONSE_BYTES
    })

    if not response then
        logs:write("error", string.format(
            "[services/main/request.lua] Ошибка запроса к main серверу. method: %s, path: %s, error: %s",
                method, path, tostring(err)))
        return nil, "main.unavailable"
    end

    return response
end

return request