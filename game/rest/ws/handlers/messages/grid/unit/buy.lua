-- game/rest/ws/handlers/messages/grid/unit/buy.lua
local logs = require("luhtp.logs")
local grid_get = require("services.grid.get")
local grid_get_key = require("services.grid.get_key")
local unit_buy = require("services.grid.unit.buy")
local unit_create = require("services.grid.unit.create")
local unit_lock = require("services.grid.unit.lock")
local build_unit = require("states.build.unit")
local transaction = require("services.transaction")
local messages = require("rest.ws.modules.messages")

local buy = function (result, data, ws)
    local user_id = ws.user_id
    local x, y = data.x, data.y
    local army_type = data.army_type
    local army_count = data.army_count

    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/unit/buy.lua] Некорректная позиция x. user_id: %s, X: %s, тип: %s",
                tostring(user_id), tostring(x), type(x)))
        result.error = "common.x_invalid"
        return
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/unit/buy.lua] Некорректная позиция y. user_id: %s, Y: %s, тип: %s",
                tostring(user_id), tostring(y), type(y)))
        result.error = "common.y_invalid"
        return
    end
    if type(army_type) ~= "number" or army_type % 1 ~= 0 or army_type < 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/unit/buy.lua] Некорректный тип юнита. user_id: %s, army_type: %s, тип: %s",
                tostring(user_id), tostring(army_type), type(army_type)))
        result.error = "unit.army_type_invalid"
        return
    end
    if type(army_count) ~= "number" or army_count % 1 ~= 0 or army_count < 1 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/unit/buy.lua] Некорректное количество юнитов. user_id: %s, army_count: %s, тип: %s",
                tostring(user_id), tostring(army_count), type(army_count)))
        result.error = "unit.count_invalid"
        return
    end

    local tx_error
    local tx_callback = function ()
        local row, row_err = grid_get_key(x, y, "user_id, build_type, build_level, build_timer, army_id, army_type, unit_timer", true)

        if not row then
            tx_error = row_err or "grid.cell_not_found"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/unit/buy.lua] Клетка не найдена. user_id: %d, X: %d, Y: %d, ошибка: %s",
                    user_id, x, y, tostring(row_err)))
            error(tx_error)
        end

        local cell_user_id = row[1]
        local build_type = row[2]
        local build_level = row[3]
        local build_timer = row[4]
        local army_id = row[5]
        local cell_army_type = row[6]
        local unit_timer = row[7]

        if cell_user_id ~= user_id then
            tx_error = "grid.cell_not_own"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/unit/buy.lua] Клетка не принадлежит игроку. user_id: %d, владелец: %s, X: %d, Y: %d",
                    user_id, tostring(cell_user_id), x, y))
            error(tx_error)
        end

        if army_id ~= nil and army_id ~= user_id then
            tx_error = "unit.army_exists"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/unit/buy.lua] На клетке стоит чужая армия. user_id: %d, army_id: %s, X: %d, Y: %d",
                    user_id, tostring(army_id), x, y))
            error(tx_error)
        end

        if cell_army_type ~= nil and cell_army_type ~= army_type then
            tx_error = "unit.army_exists"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/unit/buy.lua] На клетке уже армия другого типа. user_id: %d, army_type: %d, тип на клетке: %s, X: %d, Y: %d",
                    user_id, army_type, tostring(cell_army_type), x, y))
            error(tx_error)
        end

        if army_id ~= nil and type(unit_timer) == "number" and unit_timer > os.time() then
            tx_error = "unit.busy"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/unit/buy.lua] Армия на клетке заблокирована, найм поверх запрещён. user_id: %d, X: %d, Y: %d, unit_timer: %d",
                    user_id, x, y, unit_timer))
            error(tx_error)
        end

        if type(build_type) ~= "number" then
            tx_error = "unit.produce_forbidden"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/unit/buy.lua] На клетке нет здания-производителя. user_id: %d, X: %d, Y: %d",
                    user_id, x, y))
            error(tx_error)
        end

        if type(build_timer) == "number" and build_timer > os.time() then
            tx_error = "build.cell_locked"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/unit/buy.lua] Здание ещё не достроено. user_id: %d, X: %d, Y: %d, build_timer: %d",
                    user_id, x, y, build_timer))
            error(tx_error)
        end

        local build_level_int = type(build_level) == "number" and math.floor(build_level) or 0

        local production = build_unit[build_type]
        local levels = production and production[army_type] or nil
        local max_batch = levels and levels[build_level_int] or nil

        if type(max_batch) ~= "number" or max_batch <= 0 then
            tx_error = "unit.produce_forbidden"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/unit/buy.lua] Здание не производит этот тип юнитов на текущем уровне. user_id: %d, X: %d, Y: %d, build_type: %d, build_level: %d, army_type: %d",
                    user_id, x, y, build_type, build_level_int, army_type))
            error(tx_error)
        end

        if army_count > max_batch then
            tx_error = "unit.batch_exceeded"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/unit/buy.lua] Превышен лимит найма за приказ. user_id: %d, X: %d, Y: %d, army_count: %d, max_batch: %d",
                    user_id, x, y, army_count, max_batch))
            error(tx_error)
        end

        local ok_buy, buy_err = unit_buy(user_id, army_type, army_count)

        if not ok_buy then
            tx_error = buy_err or "unit.create_failed"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/unit/buy.lua] Оплата найма не выполнена. user_id: %d, X: %d, Y: %d, army_type: %d, army_count: %d, ошибка: %s",
                    user_id, x, y, army_type, army_count, tostring(buy_err)))
            error(tx_error)
        end

        local ok_create, create_err = unit_create(x, y, army_type, army_count, user_id)

        if not ok_create then
            tx_error = create_err or "unit.create_failed"
            logs:write("error",
                string.format("[rest/ws/handlers/messages/grid/unit/buy.lua] Ошибка создания армии. user_id: %d, X: %d, Y: %d, army_type: %d, army_count: %d, ошибка: %s",
                    user_id, x, y, army_type, army_count, tostring(create_err)))
            error(tx_error)
        end

        local ok_lock, lock_err = unit_lock(x, y)

        if not ok_lock then
            tx_error = lock_err or "unit.lock_failed"
            logs:write("error",
                string.format("[rest/ws/handlers/messages/grid/unit/buy.lua] Ошибка блокировки армии после найма. user_id: %d, X: %d, Y: %d, ошибка: %s",
                    user_id, x, y, tostring(lock_err)))
            error(tx_error)
        end
    end

    local ok, err = transaction("rest/ws/handlers/messages/grid/unit/buy.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(err)
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/unit/buy.lua] Найм юнитов не выполнен. user_id: %s, X: %d, Y: %d, army_type: %d, army_count: %d, ошибка: %s",
                tostring(user_id), x, y, army_type, army_count, message))
        result.error = message
        return
    end

    local cell = grid_get(x, y)

    if cell then
        messages.send_visible("cell_update", cell, x, y)
    end

    logs:write("info",
        string.format("[rest/ws/handlers/messages/grid/unit/buy.lua] Юниты наняты. user_id: %d, X: %d, Y: %d, army_type: %d, army_count: %d",
            user_id, x, y, army_type, army_count))

    result.data = { x = x, y = y } -- TODO: экономим gc, проверить нужны ли вообще эти данные на клиенте
end

return buy