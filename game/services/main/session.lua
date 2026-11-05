-- game/services/main/session.lua
local cjson = require("cjson")
local request = require("services.main.request")
local logs = require("luhtp.logs")

local MAX_CODE_LENGTH = 64
local MAX_TOKEN_LENGTH = 256

local decode_body = function (body)
    if type(body) ~= "string" or body == "" then
        return nil, "Пустой ответ main сервера"
    end

    local ok, data = pcall(cjson.decode, body)

    if not ok then
        logs:write("error", string.format(
            "[services/main/session.lua] Ошибка декодирования ответа main сервера. error: %s",
                tostring(data)))
        return nil, "Некорректный ответ main сервера"
    end

    if type(data) ~= "table" then
        logs:write("error", string.format(
            "[services/main/session.lua] Ответ main сервера не является объектом. тип: %s",
                type(data)))
        return nil, "Некорректный ответ main сервера"
    end

    return data
end

local get_profile = function (token)
    local response, err = request("GET", "/user/profile", token)

    if not response then
        return nil, err
    end

    if response.status ~= 200 then
        logs:write("warning", string.format(
            "[services/main/session.lua] Main сервер отклонил сессию. status: %s",
                tostring(response.status)))
        return nil, "Сессия не найдена или истекла"
    end

    local user, decode_err = decode_body(response.body)

    if not user then
        return nil, decode_err
    end

    local user_id = tonumber(user.id)

    if not user_id then
        logs:write("error", string.format(
            "[services/main/session.lua] Main сервер вернул не валидный user_id. тип: %s",
                type(user.id)))
        return nil, "Некорректный профиль пользователя"
    end

    user.id = user_id

    return user
end

local exchange_code = function (code)
    if type(code) ~= "string" then
        logs:write("warning", string.format(
            "[services/main/session.lua] Код авторизации не является строкой. тип: %s",
                type(code)))
        return nil, nil, "Не валидный код авторизации"
    end

    if code == "" then
        logs:write("warning", "[services/main/session.lua] Передан пустой код авторизации")
        return nil, nil, "Не валидный код авторизации"
    end

    if #code > MAX_CODE_LENGTH then
        logs:write("warning", string.format(
            "[services/main/session.lua] Код авторизации слишком большой. размер: %d",
                #code))
        return nil, nil, "Не валидный код авторизации"
    end

    if not code:match("^[%w%-_]+$") then
        logs:write("warning", string.format(
            "[services/main/session.lua] Код авторизации содержит недопустимые символы. код: %s",
                code))
        return nil, nil, "Не валидный код авторизации"
    end

    local response, err = request("GET", "/server/auth/" .. code)

    if not response then
        return nil, nil, err
    end

    if response.status ~= 200 then
        logs:write("warning", string.format(
            "[services/main/session.lua] Main сервер отклонил код авторизации. status: %s",
                tostring(response.status)))
        return nil, nil, "Код авторизации не найден или истёк"
    end

    local data, decode_err = decode_body(response.body)

    if not data then
        return nil, nil, decode_err
    end

    local token = data.token

    if type(token) ~= "string" or token == "" or #token > MAX_TOKEN_LENGTH then
        logs:write("error", string.format(
            "[services/main/session.lua] Main сервер вернул не валидный токен. тип: %s",
                type(token)))
        return nil, nil, "Некорректный ответ main сервера"
    end

    local user, profile_err = get_profile(token)

    if not user then
        return nil, nil, profile_err
    end

    logs:write("info", string.format(
        "[services/main/session.lua] Сессия успешно получена из main. user_id: %d, username: %s",
            user.id, tostring(user.username)))

    return token, user, nil
end

local exports = {}

exports.get_profile = get_profile
exports.exchange_code = exchange_code

return exports