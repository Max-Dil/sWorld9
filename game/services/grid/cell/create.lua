-- game/services/grid/cell/create.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local cell_check = require("services.grid.cell.check")
local spawn_on_create = require("services.grid.spawn.on_create")
local squads_bump_limit = require("services.user.squads").bump_limit
local transaction = require("services.transaction")

local create = function(x, y, user_id, wood, stone, iron, gold, invader_id)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/create.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/create.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format(
                "[services/grid/cell/create.lua] id игрока должен быть целым числом. ID: %s, Тип: %s",
                    tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end
    if invader_id ~= nil and (type(invader_id) ~= "number" or invader_id % 1 ~= 0 or invader_id == user_id) then
        logs:write("warning",
            string.format(
                "[services/grid/cell/create.lua] id захватчика должен быть целым числом и не совпадать с владельцем. Invader_ID: %s, User_ID: %d",
                    tostring(invader_id), user_id))
        return nil, "common.user_id_invalid"
    end

    local is_exists = cell_check(x, y)

    if is_exists then
        logs:write("warning",
            string.format(
                "[services/grid/cell/create.lua] На этом месте пытались создать клетку, но место занято. X: %d, Y: %d, User_ID: %d",
                    x, y, user_id))
        return nil, "grid.cell_exists"
    end

    wood = wood or math.random(0, 5000)
    stone = stone or math.random(0, 4000)
    iron = iron or math.random(0, 3000)
    gold = gold or math.random(0, 2000)

    local tx_error
    local tx_callback = function()
        local stmt, err = sqlite:prepare([[
            INSERT INTO cells
            (
                user_id,
                invader_id,
                x, y,

                wood,
                stone,
                iron,
                gold
            )
            VALUES
            (
                ?,
                ?,
                ?, ?,

                ?,
                ?,
                ?,
                ?
            );
        ]])

        if not stmt then
            tx_error = "common.prepare_failed"
            logs:write("error",
                string.format("[services/grid/cell/create.lua] Ошибка подготовки запроса к бд. Ошибка: %s",
                    tostring(err)))
            error(tx_error)
        end

        stmt:bind_values(
            user_id,
            invader_id,
            x, y,

            wood,
            stone,
            iron,
            gold
        )

        local res = stmt:step()

        if res ~= sqlite.DONE then
            tx_error = "grid.cell_create_failed"
            logs:write("error",
                string.format("[services/grid/cell/create.lua] Ошибка создания новой клетки. Ошибка: %s, User_ID: %d, Invader_ID: %s, X: %d, Y: %d, wood: %d, stone: %d, iron: %d, gold: %d",
                        tostring(sqlite:errmsg()), user_id, tostring(invader_id), x, y, wood, stone, iron, gold))
            error(tx_error)
        end

        local ok_cells, cells_err = sqlite:execute("UPDATE users SET count_cells = count_cells + 1 WHERE id = ?;", user_id)

        if ok_cells ~= sqlite.DONE then
            tx_error = "grid.cell_create_failed"
            logs:write("error",
                string.format("[services/grid/cell/create.lua] Ошибка обновления счётчика клеток. User_ID: %d, X: %d, Y: %d, ошибка: %s",
                        user_id, x, y, tostring(cells_err) or tostring(sqlite:errmsg())))
            error(tx_error)
        end

        local ok_limit, limit_err = squads_bump_limit(user_id)

        if not ok_limit then
            tx_error = "grid.cell_create_failed"
            logs:write("error",
                string.format("[services/grid/cell/create.lua] Ошибка пересчёта лимита отрядов. User_ID: %d, X: %d, Y: %d, ошибка: %s",
                        user_id, x, y, tostring(limit_err)))
            error(tx_error)
        end

        if invader_id ~= nil then
            local ok_captured, captured_err = sqlite:execute("UPDATE users SET captured_territories = captured_territories + 1 WHERE id = ?;", invader_id)

            if ok_captured ~= sqlite.DONE then
                tx_error = "grid.cell_create_failed"
                logs:write("error",
                    string.format("[services/grid/cell/create.lua] Ошибка обновления счётчика захваченных клеток. Invader_ID: %d, User_ID: %d, X: %d, Y: %d, ошибка: %s",
                            invader_id, user_id, x, y, tostring(captured_err) or tostring(sqlite:errmsg())))
                error(tx_error)
            end

            local ok_invader_limit, invader_limit_err = squads_bump_limit(invader_id)

            if not ok_invader_limit then
                tx_error = "grid.cell_create_failed"
                logs:write("error",
                    string.format("[services/grid/cell/create.lua] Ошибка пересчёта лимита отрядов захватчика. Invader_ID: %d, User_ID: %d, X: %d, Y: %d, ошибка: %s",
                            invader_id, user_id, x, y, tostring(invader_limit_err)))
                error(tx_error)
            end
        end

        local ok_spawn, spawn_err = spawn_on_create(x, y)

        if not ok_spawn then
            tx_error = "grid.spawn_update_failed"
            logs:write("error",
                string.format(
                    "[services/grid/cell/create.lua] Ошибка пересчёта мест спавна после создания клетки. X: %d, Y: %d, ошибка: %s",
                        x, y, tostring(spawn_err)))
            error(tx_error)
        end
    end

    local ok, err = transaction("services/grid/cell/create.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(err)

        logs:write("error",
            string.format(
                "[services/grid/cell/create.lua] Ошибка создания клетки. Ошибка: %s, User_ID: %d, X: %d, Y: %d",
                    message, user_id, x, y))

        return nil, message
    end

    logs:write("info",
        string.format("[services/grid/cell/create.lua] Создана новая клетка. X: %d, Y: %d, User_ID: %d, Invader_ID: %s",
            x, y, user_id, tostring(invader_id)))

    return true
end

return create