-- main/services/user/resume/get.lua
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")
local constants = require("services.user.resume.constants")

local get = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[main/services/user/resume/get.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    if user_id <= constants.GUEST_USER_ID then
        return nil, nil
    end

    local ok, value, err = pcall(redis.command, redis, "GET", constants.KEY_PREFIX .. user_id)

    if not ok then
        logs:write("error",
            string.format("[main/services/user/resume/get.lua] Ошибка Redis при получении сервера. user_id: %d, ошибка: %s",
                user_id, tostring(value)))
        return nil, "resume.get_failed"
    end

    if err then
        logs:write("error",
            string.format("[main/services/user/resume/get.lua] Ошибка Redis при получении сервера. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, "resume.get_failed"
    end

    if not value then
        return nil, nil
    end

    local server_id = tonumber(value)

    if not server_id or server_id % 1 ~= 0 or server_id < 1 then
        logs:write("error",
            string.format("[main/services/user/resume/get.lua] Сохранён не валидный server_id. user_id: %d, значение: %s",
                user_id, tostring(value)))
        return nil, "resume.invalid_value"
    end

    logs:write("info",
        string.format("[main/services/user/resume/get.lua] Сервер для продолжения найден. user_id: %d, server_id: %d",
            user_id, server_id))

    return server_id, nil
end

return get