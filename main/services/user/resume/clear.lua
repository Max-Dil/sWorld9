-- main/services/user/resume/clear.lua
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")
local constants = require("services.user.resume.constants")

local clear = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[main/services/user/resume/clear.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    if user_id <= constants.GUEST_USER_ID then
        return true
    end

    local ok, result, err = pcall(redis.command, redis, "DEL", constants.KEY_PREFIX .. user_id)

    if not ok then
        logs:write("error",
            string.format("[main/services/user/resume/clear.lua] Ошибка Redis при удалении сервера. user_id: %d, ошибка: %s",
                user_id, tostring(result)))
        return nil, "resume.clear_failed"
    end

    if err then
        logs:write("error",
            string.format("[main/services/user/resume/clear.lua] Ошибка Redis при удалении сервера. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, "resume.clear_failed"
    end

    logs:write("info",
        string.format("[main/services/user/resume/clear.lua] Запись о сервере удалена. user_id: %d, удалено: %s",
            user_id, tostring(result)))

    return true
end

return clear