-- game/services/user/all/stats_rows.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local stats_rows = function ()
    local stmt, err = sqlite:prepare([[
        SELECT id, count_cells, money, wood, stone, iron, gold, military
        FROM users
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/user/all/stats_rows.lua] Не удалось подготовить запрос статистики игроков. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    local rows = {}
    local total = 0

    for row in stmt:nrows() do
        if type(row.id) == "number" and row.id % 1 == 0 and row.id > 0 then
            total = total + 1
            rows[total] = row
        else
            logs:write("warning", string.format(
                "[services/user/all/stats_rows.lua] Некорректная строка статистики игрока. id: %s",
                    tostring(row.id)))
        end
    end

    return rows
end

return stats_rows