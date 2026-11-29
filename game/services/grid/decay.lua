-- game/services/grid/decay.lua
local logs = require("luhtp.logs")
local config = require("libs.config")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local neutralize = require("services.grid.cell.neutralize")

local default_days = 27
local default_rate = 1

local decay = function ()
    local days = config.get_number("USER_INACTIVITY_DAYS")

    if not days or days <= 0 or days % 1 ~= 0 then
        if days then
            logs:write("warning",
                string.format("[services/grid/decay.lua] Некорректный USER_INACTIVITY_DAYS, используется значение по умолчанию. значение: %s",
                    tostring(days)))
        end
        days = default_days
    end

    local rate = config.get_number("USER_INACTIVITY_RATE_PERCENT")

    if not rate or rate <= 0 or rate > 100 then
        if rate then
            logs:write("warning",
                string.format("[services/grid/decay.lua] Некорректный USER_INACTIVITY_RATE_PERCENT, используется значение по умолчанию. значение: %s",
                    tostring(rate)))
        end
        rate = default_rate
    end

    local cutoff = os.time() - days * 86400

    local stmt, err = sqlite:prepare([[
        SELECT users.id
        FROM users
        WHERE users.is_bot = 0
            AND (users.last_active_at IS NULL OR users.last_active_at <= ?)
            AND EXISTS (SELECT 1 FROM cells WHERE cells.user_id = users.id)
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/grid/decay.lua] Ошибка подготовки запроса неактивных игроков. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(cutoff)

    local res = stmt:step()

    if res ~= sqlite.ROW and res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/grid/decay.lua] Ошибка выполнения запроса неактивных игроков. код: %d, ошибка: %s",
                res, tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    local ids = {}

    while res == sqlite.ROW do
        ids[#ids + 1] = stmt:get_value(0)
        res = stmt:step()
    end

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/grid/decay.lua] Ошибка чтения неактивных игроков. код: %d, ошибка: %s",
                res, tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    local cells = {}
    local user_set = {}
    local users = {}
    local neutralized = 0

    if #ids > 0 then
        local tx_error

        local ok, err_tx = transaction("services/grid/decay.lua", function()
            for i = 1, #ids do
                local user_id = ids[i]

                local count_stmt, count_err = sqlite:prepare("SELECT COUNT(*) FROM cells WHERE user_id = ?")

                if not count_stmt then
                    logs:write("error",
                        string.format("[services/grid/decay.lua] Ошибка подготовки запроса количества клеток. user_id: %d, ошибка: %s",
                            user_id, tostring(count_err or sqlite:errmsg())))
                    tx_error = "common.prepare_failed"
                    error(tx_error)
                end

                count_stmt:bind_values(user_id)

                local count_res = count_stmt:step()

                if count_res ~= sqlite.ROW then
                    logs:write("error",
                        string.format("[services/grid/decay.lua] Ошибка подсчёта клеток игрока. user_id: %d, код: %s, ошибка: %s",
                            user_id, tostring(count_res), tostring(sqlite:errmsg())))
                    tx_error = "common.execute_failed"
                    error(tx_error)
                end

                local count = count_stmt:get_value(0)
                local portion = math.ceil(count * rate / 100)

                if portion < 1 then
                    portion = 1
                end

                if portion > count then
                    portion = count
                end

                local pick_stmt, pick_err = sqlite:prepare("SELECT x, y FROM cells WHERE user_id = ? ORDER BY RANDOM() LIMIT ?")

                if not pick_stmt then
                    logs:write("error",
                        string.format("[services/grid/decay.lua] Ошибка подготовки запроса выбора клеток. user_id: %d, ошибка: %s",
                            user_id, tostring(pick_err or sqlite:errmsg())))
                    tx_error = "common.prepare_failed"
                    error(tx_error)
                end

                pick_stmt:bind_values(user_id, portion)

                local pick_res = pick_stmt:step()

                if pick_res ~= sqlite.ROW and pick_res ~= sqlite.DONE then
                    logs:write("error",
                        string.format("[services/grid/decay.lua] Ошибка выполнения запроса выбора клеток. user_id: %d, код: %s, ошибка: %s",
                            user_id, tostring(pick_res), tostring(sqlite:errmsg())))
                    tx_error = "common.execute_failed"
                    error(tx_error)
                end

                local picked = {}

                while pick_res == sqlite.ROW do
                    picked[#picked + 1] = { x = pick_stmt:get_value(0), y = pick_stmt:get_value(1) }
                    pick_res = pick_stmt:step()
                end

                if pick_res ~= sqlite.DONE then
                    logs:write("error",
                        string.format("[services/grid/decay.lua] Ошибка чтения выбранных клеток. user_id: %d, код: %d, ошибка: %s",
                            user_id, pick_res, tostring(sqlite:errmsg())))
                    tx_error = "common.execute_failed"
                    error(tx_error)
                end

                local done = 0

                for j = 1, #picked do
                    local x = picked[j].x
                    local y = picked[j].y

                    local ok_cell, cell_invader_id = neutralize(x, y)

                    if not ok_cell then
                        logs:write("error",
                            string.format("[services/grid/decay.lua] Ошибка нейтрализации клетки. user_id: %d, X: %d, Y: %d, код: %s",
                                user_id, x, y, tostring(cell_invader_id)))
                        tx_error = cell_invader_id or "grid.neutralize_failed"
                        error(tx_error)
                    end

                    done = done + 1
                    neutralized = neutralized + 1

                    cells[#cells + 1] = { x = x, y = y }

                    if not user_set[user_id] then
                        user_set[user_id] = true
                        users[#users + 1] = user_id
                    end

                    if type(cell_invader_id) == "number" and not user_set[cell_invader_id] then
                        user_set[cell_invader_id] = true
                        users[#users + 1] = cell_invader_id
                    end
                end

                logs:write("info",
                    string.format("[services/grid/decay.lua] Клетки неактивного игрока нейтрализованы. user_id: %d, клеток: %d/%d",
                        user_id, done, count))
            end
        end)

        if not ok then
            logs:write("error",
                string.format("[services/grid/decay.lua] Нейтрализация клеток неактивных игроков не выполнена. ошибка: %s",
                    tostring(tx_error or err_tx)))
            return nil, tx_error or err_tx
        end
    end

    logs:write("info",
        string.format("[services/grid/decay.lua] Нейтрализация клеток неактивных игроков завершена. игроков: %d, клеток: %d",
            #users, neutralized))

    return cells, users
end

return decay