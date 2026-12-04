-- game/services/main/session/exchange_code.lua
local request = require("services.main.request")
local logs = require("luhtp.logs")
local decode_body = require("services.main.session.decode_body")
local get_profile = require("services.main.session.get_profile")

local exchange_code = function (code)
    if type(code) ~= "string" then
        logs:write("warning", string.format(
            "[services/main/session/exchange_code.lua] Код авторизации не является строкой. тип: %s",
                type(code)))
        return nil, nil, "auth.invalid_code"
    end

    if code == "" then
        logs:write("warning",
            string.format("[services/main/session/exchange_code.lua] Передан пустой код авторизации"))
        return nil, nil, "auth.invalid_code"
    end

    if #code > 64 then
        logs:write("warning", string.format(
            "[services/main/session/exchange_code.lua] Код авторизации слишком большой. размер: %d",
                #code))
        return nil, nil, "auth.invalid_code"
    end

    if not code:match("^[%w%-_]+$") then
        logs:write("warning", string.format(
            "[services/main/session/exchange_code.lua] Код авторизации содержит недопустимые символы. код: %s",
                code))
        return nil, nil, "auth.invalid_code"
    end

    local response, err = request("GET", "/server/auth/" .. code)

    if not response then
        return nil, nil, err
    end

    if response.status ~= 200 then
        logs:write("warning", string.format(
            "[services/main/session/exchange_code.lua] Main сервер отклонил код авторизации. status: %s",
                tostring(response.status)))
        return nil, nil, "auth.code_not_found"
    end

    local data, decode_err = decode_body(response.body)

    if not data then
        return nil, nil, decode_err
    end

    local token = data.token

    if type(token) ~= "string" or token == "" or #token > 43 then
        logs:write("error", string.format(
            "[services/main/session/exchange_code.lua] Main сервер вернул не валидный токен. тип: %s",
                type(token)))
        return nil, nil, "main.invalid_response"
    end

    local user, profile_err = get_profile(token)

    if not user then
        return nil, nil, profile_err
    end

    logs:write("info", string.format(
        "[services/main/session/exchange_code.lua] Сессия успешно получена из main. user_id: %d, username: %s",
            user.id, tostring(user.username)))

    return token, user, nil
end

return exchange_code