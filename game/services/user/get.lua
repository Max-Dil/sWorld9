-- game/services/user/get.lua
local db   = require("db.init")
local logs = require("luhtp.logs")

local get = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/user/get.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user_id не является целым числом"
    end

    local stmt, err = db:prepare("SELECT * FROM users WHERE id = ?")
    if not stmt then
        logs:write("error", string.format(
            "[services/user/get.lua] Не удалось подготовить запрос. user_id: %d, ошибка: %s",
                user_id, err or db:errmsg()))
        return nil, "Не удалось подготовить запрос"
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res == db.ROW then
        return stmt:get_names_values()
    elseif res == db.DONE then
        logs:write("warning", string.format(
            "[services/user/get.lua] Данные игрока не найдены. user_id: %d",
                user_id))
        return nil, "Данные игрока не найдены"
    else
        logs:write("error", string.format(
            "[services/user/get.lua] Ошибка при выполнении запроса. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), db:errmsg()))
        return nil, "Ошибка при выполнении запроса"
    end
end

return get