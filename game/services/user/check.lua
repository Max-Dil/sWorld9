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

    -- TODO: ошибку подготовки запроса не обрабатывают
    local res = sqlite:execute("SELECT 1 FROM users WHERE id = ? LIMIT 1", user_id)
    return res == sqlite.ROW
end

return check