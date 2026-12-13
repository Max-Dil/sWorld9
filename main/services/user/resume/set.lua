-- main/services/user/resume/set.lua
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")
local constants = require("services.user.resume.constants")

local set = function (user_id, server_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[main/services/user/resume/set.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    if user_id <= constants.GUEST_USER_ID then
        return true
    end

    if type(server_id) ~= "number" or server_id % 1 ~= 0 or server_id < 1 then
        logs:write("warning",
            string.format("[main/services/user/resume/set.lua] server_id не является целым числом. server_id: %s, тип: %s",
                tostring(server_id), type(server_id)))
        return nil, "server.server_id_invalid"
    end

    local ok, result, err = pcall(redis.command, redis,
        "SETEX",
        constants.KEY_PREFIX .. user_id,
        constants.TTL,
        server_id)

    if not ok then
        logs:write("error",
            string.format("[main/services/user/resume/set.lua] Ошибка Redis при сохранении сервера. user_id: %d, server_id: %d, ошибка: %s",
                user_id, server_id, tostring(result)))
        return nil, "resume.set_failed"
    end

    if not result then
        logs:write("error",
            string.format("[main/services/user/resume/set.lua] Redis не сохранил сервер. user_id: %d, server_id: %d, ошибка: %s",
                user_id, server_id, tostring(err)))
        return nil, "resume.set_failed"
    end

    logs:write("info",
        string.format("[main/services/user/resume/set.lua] Сервер для продолжения сохранён. user_id: %d, server_id: %d",
            user_id, server_id))

    return true
end

return set