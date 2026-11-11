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

    local res, err = sqlite:execute("SELECT 1 FROM users WHERE id = ? LIMIT 1", user_id)

    if not res then
        logs:write("error", string.format(
            "[services/user/check.lua] Не удалось подготовить запрос. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, "common.prepare_failed"
    end

    return res == sqlite.ROW
end

return check