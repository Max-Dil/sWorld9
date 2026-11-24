-- game/services/stats/report.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local cjson = require("cjson")
local system_send = require("services.mail.system_send")

local get_last_two = function (user_id)
    local stmt, err = sqlite:prepare([[
        SELECT day, count_cells, money, wealth, military
        FROM user_stats
        WHERE user_id = ?
        ORDER BY day DESC
        LIMIT 2
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/stats/report.lua] Не удалось подготовить запрос снапшотов. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil
    end

    stmt:bind_values(user_id)

    local rows = {}

    for row in stmt:nrows() do
        rows[#rows + 1] = row
    end

    return rows
end

local build_delta = function (cur, prev)
    if cur == prev then
        return "±0"
    elseif cur > prev then
        return "+" .. (cur - prev)
    else
        return "-" .. (prev - cur)
    end
end

local report = function ()
    local stmt, err = sqlite:prepare("SELECT id FROM users") -- TODO: использовать user.get_key

    if not stmt then
        logs:write("error", string.format(
            "[services/stats/report.lua] Не удалось подготовить запрос игроков. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "stats.report_failed"
    end

    local user_ids = {}

    for row in stmt:nrows() do
        if type(row.id) == "number" and row.id % 1 == 0 then
            user_ids[#user_ids + 1] = row.id
        end
    end

    local sent = 0

    for i = 1, #user_ids do
        local user_id = user_ids[i]
        local rows = get_last_two(user_id)

        if rows and rows[1] then
            local cur = rows[1]
            local prev = rows[2]

            local prev_territory = prev and prev.count_cells or 0
            local prev_wealth = prev and prev.wealth or 0
            local prev_army = prev and prev.military or 0

            local cur_territory = cur.count_cells or 0
            local cur_wealth = cur.wealth or 0
            local cur_army = cur.military or 0

            local data_ok, data_encoded = pcall(cjson.encode, {
                territory = { prev = prev_territory, cur = cur_territory },
                wealth = { prev = prev_wealth, cur = cur_wealth },
                army = { prev = prev_army, cur = cur_army }
            })

            if not data_ok then
                data_encoded = nil
            end

            local subject = string.format("Ежедневный отчёт за %s", os.date("%d.%m.%Y"))

            local body = string.format(
                "Территория: %d клеток (%s)\nБогатство: %d монет (%s)\nАрмия: %d военных (%s)",
                cur_territory, build_delta(cur_territory, prev_territory),
                cur_wealth, build_delta(cur_wealth, prev_wealth),
                cur_army, build_delta(cur_army, prev_army))

            local ok, serr = system_send(user_id, "report", subject, body, data_encoded)

            if ok then
                sent = sent + 1
            else
                logs:write("error", string.format(
                    "[services/stats/report.lua] Не удалось отправить отчёт. user_id: %d, код: %s",
                        user_id, tostring(serr)))
            end
        end
    end

    logs:write("info", string.format(
        "[services/stats/report.lua] Отчёты отправлены. игроков: %d",
            sent))

    return sent
end

return report