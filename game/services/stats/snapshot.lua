-- game/services/stats/snapshot.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local wealth = require("services.stats.wealth")

local snapshot = function ()
    local stmt, err = sqlite:prepare([[
        SELECT id, count_cells, money, wood, stone, iron, gold, military
        FROM users
    ]]) -- TODO: использовать user.get_key

    if not stmt then
        logs:write("error", string.format(
            "[services/stats/snapshot.lua] Не удалось подготовить запрос игроков. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "stats.snapshot_failed"
    end

    local rows = {}

    for row in stmt:nrows() do
        rows[#rows + 1] = row
    end

    local day = math.floor(os.time() / 86400)
    local now = os.time()
    local count = 0

    for i = 1, #rows do
        local row = rows[i]
        local user_id = row.id

        if type(user_id) == "number" and user_id % 1 == 0 then
            local count_cells = type(row.count_cells) == "number" and row.count_cells or 0
            local money = type(row.money) == "number" and row.money or 0
            local military = type(row.military) == "number" and row.military or 0
            local wealth_value = wealth(money, row.wood, row.stone, row.iron, row.gold)

            local res, ierr = sqlite:execute([[
                INSERT OR REPLACE INTO user_stats (
                    user_id, day, count_cells, money, wealth, military, created_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?)
            ]], user_id, day, count_cells, money, wealth_value, military, now)

            if res ~= sqlite.DONE then
                logs:write("error", string.format(
                    "[services/stats/snapshot.lua] Не удалось записать снапшот. user_id: %d, ошибка: %s",
                        user_id, tostring(ierr or sqlite:errmsg())))
            else
                count = count + 1
            end
        end
    end

    logs:write("info", string.format(
        "[services/stats/snapshot.lua] Снапшоты записаны. игроков: %d, day: %d",
            count, day))

    return count
end

return snapshot