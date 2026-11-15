-- game/services/grid/set_key.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local set_key = function (x, y, set_clause, value)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/set_key.lua] x не является целым числом. x: %s, тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end

    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/set_key.lua] y не является целым числом. y: %s, тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    if type(set_clause) ~= "string" or set_clause == "" then
        logs:write("warning", string.format(
            "[services/grid/set_key.lua] set_clause не является строкой или пустой. set_clause: %s, тип: %s",
                tostring(set_clause), type(set_clause)))
        return nil, "grid.set_clause_invalid"
    end

    local sql = "UPDATE cells SET " .. set_clause .. " WHERE x = ? AND y = ?"
    local res, err

    if type(value) == "table" then
        local n = #value
        value[n + 1] = x
        value[n + 2] = y
        res, err = sqlite:execute(sql, table.unpack(value, 1, n + 2))
    elseif value == nil then
        res, err = sqlite:execute(sql, x, y)
    else
        res, err = sqlite:execute(sql, value, x, y)
    end

    if not res then
        logs:write("error",
            string.format("[services/grid/set_key.lua] Ошибка подготовки запроса к бд. X: %d, Y: %d, ошибка: %s",
                x, y, tostring(err)))
        return nil, "common.prepare_failed"
    end

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/grid/set_key.lua] Не удалось обновить данные. x: %d, y: %d, set_clause: %s, код: %s, ошибка: %s",
                x, y, set_clause, tostring(res), sqlite:errmsg()))
        return nil, "grid.update_failed"
    end

    return true
end

return set_key