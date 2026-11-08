-- game/services/user/get_key.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local get_key = function (user_id, key, is_arr)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/user/get_key.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user_id не является целым числом"
    end

    if type(key) ~= "string" or key == "" then
        logs:write("warning", string.format(
            "[services/user/get_key.lua] key не является строкой или пустой. key: %s, тип: %s",
                tostring(key), type(key)))
        return nil, "key не является строкой или пустой"
    end

    local sql = "SELECT " .. key .. " FROM users WHERE id = ?"
    local stmt, err = sqlite:prepare(sql)
    if not stmt then
        logs:write("error", string.format(
            "[services/user/get_key.lua] Не удалось подготовить запрос. user_id: %d, key: %s, sql: %s, ошибка: %s",
                user_id, key, sql, err or sqlite:errmsg()))
        return nil, "Не удалось подготовить запрос"
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        if is_arr then
            return stmt:get_values()
        else
            return stmt:get_value(0)
        end
    elseif res == sqlite.DONE then
        logs:write("warning", string.format(
            "[services/user/get_key.lua] Данные игрока не найдены. user_id: %d, key: %s",
                user_id, key))
        return nil, "Данные игрока не найдены"
    else
        logs:write("error", string.format(
            "[services/user/get_key.lua] Ошибка при выполнении запроса. user_id: %d, key: %s, код: %s, ошибка: %s",
                user_id, key, tostring(res), sqlite:errmsg()))
        return nil, "Ошибка при выполнении запроса"
    end
end

return get_key