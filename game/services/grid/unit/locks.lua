-- game/services/grid/unit/locks.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local locks = function ()
    local sql = "SELECT x, y, unit_timer FROM cells WHERE unit_timer IS NOT NULL"
    local stmt, err = sqlite:prepare(sql)
    if not stmt then
        logs:write("error", string.format(
            "[services/grid/unit/locks.lua] Не удалось подготовить запрос. sql: %s, ошибка: %s",
                sql, err or sqlite:errmsg()))
        return nil, "Не удалось подготовить запрос"
    end

    local result = {}

    for row in stmt:nrows() do
        result[#result+1] = row
    end

    return result
end

return locks