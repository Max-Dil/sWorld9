-- game/services/grid/spawn/get_random.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local get_random = function ()
    local stmt, err = sqlite:prepare([[
        SELECT x, y
        FROM spawn_places
        ORDER BY RANDOM()
        LIMIT 1;
    ]])

    -- TODO: возращается ошибка спавна а надо ошибку подготовки sql запроса
    if not stmt then
        logs:write("error",
            string.format("[services/grid/spawn/get_random.lua] Ошибка подготовки запроса: %s",
                tostring(err)))
        return nil, "grid.spawn_random_failed"
    end

    local res = stmt:step()

    if res == sqlite.ROW then
        local row = stmt:get_values()

        if not row then
            logs:write("error",
                "[services/grid/spawn/get_random.lua] SQLite вернул ROW, но строка не получена")
            return nil, "grid.spawn_random_failed"
        end

        local x = row[1]
        local y = row[2]

        if type(x) ~= "number" or x % 1 ~= 0 or type(y) ~= "number" or y % 1 ~= 0 then
            logs:write("error",
                string.format("[services/grid/spawn/get_random.lua] Некорректная строка spawn_places. X: %s, Y: %s",
                    tostring(x), tostring(y)))
            return nil, "grid.spawn_random_failed"
        end

        return x, y
    end

    if res == sqlite.DONE then
        logs:write("warning",
            "[services/grid/spawn/get_random.lua] Нет доступных мест для спавна")
        return nil, "grid.spawn_not_found"
    end

    logs:write("error",
        string.format("[services/grid/spawn/get_random.lua] Ошибка получения случайного места спавна. Код: %s, ошибка: %s",
            tostring(res), tostring(sqlite:errmsg())))

    return nil, "grid.spawn_random_failed"
end

return get_random