-- game/services/grid/city/view_point.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local WORLD_CENTER = 1024

local view_point = function ()
    local stmt, err = sqlite:prepare([[
        SELECT x, y
        FROM cities
        ORDER BY RANDOM()
        LIMIT 1;
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/grid/city/view_point.lua] Ошибка подготовки запроса: %s",
                tostring(err)))
        return nil, nil, "common.prepare_failed"
    end

    local res = stmt:step()

    if res == sqlite.ROW then
        local row = stmt:get_values()

        if not row then
            logs:write("error",
                string.format("[services/grid/city/view_point.lua] SQLite вернул ROW, но строка не получена"))
            return nil, nil, "grid.view_point_failed"
        end

        local x = row[1]
        local y = row[2]

        if type(x) ~= "number" or x % 1 ~= 0 or type(y) ~= "number" or y % 1 ~= 0 then
            logs:write("error",
                string.format("[services/grid/city/view_point.lua] Некорректная строка cities. X: %s, Y: %s",
                    tostring(x), tostring(y)))
            return nil, nil, "grid.view_point_failed"
        end

        return x, y, nil
    end

    if res == sqlite.DONE then
        logs:write("warning",
            string.format("[services/grid/city/view_point.lua] В мире нет городов, гостю отправляется центр карты"))
        return WORLD_CENTER, WORLD_CENTER, nil
    end

    logs:write("error",
        string.format("[services/grid/city/view_point.lua] Ошибка получения точки обзора. Код: %s, ошибка: %s",
            tostring(res), tostring(sqlite:errmsg())))

    return nil, nil, "grid.view_point_failed"
end

return view_point