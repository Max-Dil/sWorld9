-- game/services/grid/lock/unlock_player.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local unlock_player = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/lock/unlock_player.lua] user_id должен быть целым числом. user_id: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user_id должен быть целым числом"
    end

    local res = sqlite:execute([[
        UPDATE cells
        SET is_active = 1
        WHERE user_id = ?;
    ]], user_id)

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/grid/lock/unlock_player.lua] Ошибка выполнения запроса. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "Ошибка выполнения запроса"
    end

    logs:write("info",
        string.format("[services/grid/lock/unlock_player.lua] Все клетки игрока разблокированы. user_id: %d", user_id))

    return true
end

return unlock_player