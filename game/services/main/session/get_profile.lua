-- game/services/main/session/get_profile.lua
local request = require("services.main.request")
local logs = require("luhtp.logs")
local decode_body = require("services.main.session.decode_body")

local get_profile = function (token)
    local response, err = request("GET", "/user/profile", token)

    if not response then
        return nil, err
    end

    if response.status ~= 200 then
        logs:write("warning", string.format(
            "[services/main/session/get_profile.lua] Main сервер отклонил сессию. status: %s",
                tostring(response.status)))
        return nil, "main.session_not_found"
    end

    local user, decode_err = decode_body(response.body)

    if not user then
        return nil, decode_err
    end

    local user_id = tonumber(user.id)

    if not user_id then
        logs:write("error", string.format(
            "[services/main/session/get_profile.lua] Main сервер вернул не валидный user_id. тип: %s",
                type(user.id)))
        return nil, "main.profile_invalid"
    end

    user.id = user_id

    return user
end

return get_profile