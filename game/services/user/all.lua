-- game/services/user/all.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local ids = function ()
    local stmt, err = sqlite:prepare("SELECT id FROM users")

    if not stmt then
        logs:write("error", string.format(
            "[services/user/all.lua] Не удалось подготовить запрос id игроков. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    local user_ids = {}
    local total = 0

    for row in stmt:nrows() do
        if type(row.id) == "number" and row.id % 1 == 0 and row.id > 0 then
            total = total + 1
            user_ids[total] = row.id
        else
            logs:write("warning", string.format(
                "[services/user/all.lua] Некорректная строка id игрока. id: %s",
                    tostring(row.id)))
        end
    end

    return user_ids
end

local stats_rows = function ()
    local stmt, err = sqlite:prepare([[
        SELECT id, count_cells, money, wood, stone, iron, gold, military
        FROM users
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/user/all.lua] Не удалось подготовить запрос статистики игроков. ошибка: %s",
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
                "[services/user/all.lua] Некорректная строка статистики игрока. id: %s",
                    tostring(row.id)))
        end
    end

    return rows
end

local exports = {}

exports.ids = ids
exports.stats_rows = stats_rows

return exports