-- game/services/grid/cell/count.lua
local logs = require("luhtp.logs")
local user_get_key = require("services.user.get_key")

local count = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/count.lua] user_id должен быть целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end

    local value, err = user_get_key(user_id, "count_cells")

    if value == nil then
        logs:write("warning",
            string.format("[services/grid/cell/count.lua] Не удалось получить количество клеток игрока. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, err or "common.execute_failed"
    end

    if type(value) ~= "number" then
        logs:write("error",
            string.format("[services/grid/cell/count.lua] Некорректное количество клеток игрока. user_id: %d, value: %s",
                user_id, tostring(value)))
        return nil, "common.execute_failed"
    end

    return value
end

return count
