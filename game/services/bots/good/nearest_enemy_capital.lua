-- game/services/bots/good/nearest_enemy_capital.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local sqlite = require("db.sqlite.sqlite")
local user_get_key = require("services.user.get_key")
local build_type_id = require("states.build.type_id")
local neutral_id = require("states.grid.neutral").id

local nearest_enemy_capital = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/good/nearest_enemy_capital.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return false, "bots.id_invalid"
    end

    local capital_row, capital_err = user_get_key(user_id, "capital_X, capital_Y", true)

    if not capital_row or type(capital_row[1]) ~= "number" or type(capital_row[2]) ~= "number" then
        logs:write("warning",
            string.format("[services/bots/good/nearest_enemy_capital.lua] У бота нет столицы. user_id: %d, ошибка: %s",
                user_id, tostring(capital_err)))
        return false, "bots.no_capital"
    end

    local cx = capital_row[1]
    local cy = capital_row[2]

    local stmt, err = sqlite:prepare([[
        SELECT c.x, c.y, c.user_id, u.username
        FROM cells c
        LEFT JOIN users u ON u.id = c.user_id
        WHERE c.build_type = ? AND c.user_id IS NOT NULL AND c.user_id <> ? AND c.user_id <> ?
        ORDER BY (c.x - ?) * (c.x - ?) + (c.y - ?) * (c.y - ?) ASC
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/bots/good/nearest_enemy_capital.lua] Не удалось подготовить поиск ближайшей чужой столицы. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return false, "common.prepare_failed"
    end

    stmt:bind_values(build_type_id.capital, user_id, neutral_id, cx, cx, cy, cy)
    local res = stmt:step()

    if res == sqlite.ROW then
        local cell = {
            x = stmt:get_value(0),
            y = stmt:get_value(1),
            user_id = stmt:get_value(2),
            username = stmt:get_value(3)
        }

        local ok, encoded = pcall(cjson.encode, cell)

        if not ok or type(encoded) ~= "string" then
            logs:write("error",
                string.format("[services/bots/good/nearest_enemy_capital.lua] Не удалось закодировать ближайшую чужую столицу. user_id: %d, ошибка: %s",
                    user_id, tostring(encoded)))
            return false, "bots.encode_failed"
        end

        return true, encoded
    elseif res == sqlite.DONE then
        return false, "bots.no_enemy_capital"
    end

    logs:write("error",
        string.format("[services/bots/good/nearest_enemy_capital.lua] Ошибка поиска ближайшей чужой столицы. user_id: %d, код: %s, ошибка: %s",
            user_id, tostring(res), tostring(sqlite:errmsg())))
    return false, "common.execute_failed"
end

return nearest_enemy_capital