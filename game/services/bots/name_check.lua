-- game/services/bots/name_check.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local taken = function (name, exclude_user_id)
    local stmt, err = sqlite:prepare([[
        SELECT id FROM users
        WHERE username = ? COLLATE NOCASE AND id != ?
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/bots/name_check.lua] Не удалось подготовить запрос ника. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(name, exclude_user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return true
    elseif res == sqlite.DONE then
        return false
    else
        logs:write("error", string.format(
            "[services/bots/name_check.lua] Ошибка проверки ника. код: %s, ошибка: %s",
                tostring(res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end
end

return taken