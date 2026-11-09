-- game/services/grid/cell/count.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local count = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id <= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/count.lua] user_id должен быть положительным целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end

    local stmt, err = sqlite:prepare("SELECT count_cells FROM users WHERE id = ?;")

    if not stmt then
        logs:write("error",
            string.format("[services/grid/cell/count.lua] Ошибка подготовки запроса к бд. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(user_id)

    local res = stmt:step()

    if res == sqlite.ROW then
        return tonumber(stmt:get_value(0)) or 0
    elseif res == sqlite.DONE then
        logs:write("warning",
            string.format("[services/grid/cell/count.lua] Данные игрока не найдены. user_id: %d",
                user_id))
        return nil, "common.player_not_found"
    end

    logs:write("error",
        string.format("[services/grid/cell/count.lua] Ошибка выполнения запроса. user_id: %d, код: %s, ошибка: %s",
            user_id, tostring(res), tostring(sqlite:errmsg())))

    return nil, "common.execute_failed"
end

return count