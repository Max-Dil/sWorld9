-- game/services/user/check.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local check = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/user/check.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    local res, rows = sqlite:execute(
        "SELECT 1 FROM users WHERE id = ? LIMIT 1", user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/user/check.lua] Не удалось проверить данные. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), sqlite:errmsg()))
        return nil, "user.check_failed"
    end

    local exists = rows ~= nil and #rows > 0

    return exists
end

return check