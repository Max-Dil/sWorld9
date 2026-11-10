-- game/services/user/get.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local get = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/user/get.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    local stmt, err = sqlite:prepare("SELECT * FROM users WHERE id = ?")
    if not stmt then
        logs:write("error", string.format(
            "[services/user/get.lua] Не удалось подготовить запрос. user_id: %d, ошибка: %s",
                user_id, err or sqlite:errmsg()))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return stmt:get_named_values()
    elseif res == sqlite.DONE then
        logs:write("warning", string.format(
            "[services/user/get.lua] Данные игрока не найдены. user_id: %d",
                user_id))
        return nil, "common.player_not_found"
    else
        logs:write("error", string.format(
            "[services/user/get.lua] Ошибка при выполнении запроса. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), sqlite:errmsg()))
        return nil, "common.execute_failed"
    end
end

return get