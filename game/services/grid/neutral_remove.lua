-- game/services/grid/neutral_remove.lua
local logs = require("luhtp.logs")
local config = require("libs.config")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local cell_remove = require("services.grid.cell.remove")
local city_check = require("services.grid.city.check")
local city_remove = require("services.grid.city.remove")
local neutral_id = require("states.grid.neutral").id

local default_rate = 1

local neutral_remove = function ()
    local rate = config.get_number("NEUTRAL_REMOVE_RATE_PERCENT")

    if not rate or rate <= 0 or rate > 100 then
        if rate then
            logs:write("warning",
                string.format("[services/grid/neutral_remove.lua] Некорректный NEUTRAL_REMOVE_RATE_PERCENT, используется значение по умолчанию. значение: %s",
                    tostring(rate)))
        end
        rate = default_rate
    end

    local stmt, err = sqlite:prepare("SELECT x, y, army_id FROM cells WHERE user_id = ?")

    if not stmt then
        logs:write("error",
            string.format("[services/grid/neutral_remove.lua] Ошибка подготовки запроса нейтральных клеток. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(neutral_id)

    local res = stmt:step()

    if res ~= sqlite.ROW and res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/grid/neutral_remove.lua] Ошибка выполнения запроса нейтральных клеток. код: %d, ошибка: %s",
                res, tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    local rows = {}

    while res == sqlite.ROW do
        rows[#rows + 1] = stmt:get_names_values()
        res = stmt:step()
    end

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/grid/neutral_remove.lua] Ошибка чтения нейтральных клеток. код: %d, ошибка: %s",
                res, tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    local total = #rows

    if total == 0 then
        return {}, {}
    end

    local portion = math.ceil(total * rate / 100)

    if portion < 1 then
        portion = 1
    end

    if portion > total then
        portion = total
    end

    for i = 1, portion do
        local j = math.random(i, total)
        local swap = rows[i]
        rows[i] = rows[j]
        rows[j] = swap
    end

    local cells = {}
    local user_set = {}
    local users = {}
    local tx_error

    local ok, err_tx = transaction("services/grid/neutral_remove.lua", function()
        for i = 1, portion do
            local row = rows[i]
            local x = row.x
            local y = row.y
            local army_id = row.army_id

            if city_check(x, y) then
                local ok_city, city_err = city_remove(x, y)

                if not ok_city then
                    tx_error = city_err or "city.remove_failed"
                    error(tx_error)
                end
            end

            local ok_cell, cell_err = cell_remove(x, y, nil)

            if not ok_cell then
                tx_error = cell_err or "grid.cell_remove_failed"
                error(tx_error)
            end

            cells[#cells + 1] = { x = x, y = y }

            if army_id and not user_set[army_id] then
                user_set[army_id] = true
                users[#users + 1] = army_id
            end
        end
    end)

    if not ok then
        logs:write("error",
            string.format("[services/grid/neutral_remove.lua] Удаление нейтральных клеток не выполнено. ошибка: %s",
                tostring(tx_error or err_tx)))
        return nil, tx_error or err_tx
    end

    logs:write("info",
        string.format("[services/grid/neutral_remove.lua] Удаление нейтральных клеток завершено. всего: %d, удалено: %d",
            total, #cells))

    return cells, users
end

return neutral_remove