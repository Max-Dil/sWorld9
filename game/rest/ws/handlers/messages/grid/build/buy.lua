-- game/rest/ws/handlers/messages/grid/build/buy.lua
local logs = require("luhtp.logs")
local grid_get = require("services.grid.get")
local grid_get_key = require("services.grid.get_key")
local build_buy = require("services.grid.build.buy")
local build_constants = require("services.grid.build.constants")
local build_create = require("services.grid.build.create")
local build_lock = require("services.grid.build.lock")
local build_type_id = require("states.build.type_id")
local transaction = require("services.transaction")
local messages = require("rest.ws.modules.messages")

local buy = function (result, data, ws)
    local user_id = ws.user_id
    local x, y = data.x, data.y
    local build_type = data.build_type

    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/buy.lua] Некорректная позиция x. user_id: %s, X: %s, тип: %s",
                tostring(user_id), tostring(x), type(x)))
        result.error = "common.x_invalid"
        return
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/buy.lua] Некорректная позиция y. user_id: %s, Y: %s, тип: %s",
                tostring(user_id), tostring(y), type(y)))
        result.error = "common.y_invalid"
        return
    end
    if type(build_type) ~= "number" or build_type % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/buy.lua] Некорректный тип здания. user_id: %s, build_type: %s, тип: %s",
                tostring(user_id), tostring(build_type), type(build_type)))
        result.error = "build.type_invalid"
        return
    end

    if build_type == build_type_id.capital then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/buy.lua] Попытка построить Мэрию. user_id: %s, X: %d, Y: %d",
                tostring(user_id), x, y))
        result.error = "build.capital_forbidden"
        return
    end

    local tx_error
    local tx_callback = function ()
        local row, row_err = grid_get_key(x, y, "user_id", true)

        if not row then
            tx_error = row_err or "grid.cell_not_found"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/build/buy.lua] Клетка не найдена. user_id: %d, X: %d, Y: %d, ошибка: %s",
                    user_id, x, y, tostring(row_err)))
            error(tx_error)
        end

        if row[1] ~= user_id then
            tx_error = "grid.cell_not_own"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/build/buy.lua] Клетка не принадлежит игроку. user_id: %d, владелец: %s, X: %d, Y: %d",
                    user_id, tostring(row[1]), x, y))
            error(tx_error)
        end

        local ok_buy, buy_err = build_buy(user_id, build_type, 1, build_constants.build_energy)

        if not ok_buy then
            tx_error = buy_err or "build.create_failed"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/build/buy.lua] Оплата здания не выполнена. user_id: %d, X: %d, Y: %d, build_type: %d, ошибка: %s",
                    user_id, x, y, build_type, tostring(buy_err)))
            error(tx_error)
        end

        local ok_create, create_err = build_create(x, y, build_type, 1)

        if not ok_create then
            tx_error = create_err or "build.create_failed"
            logs:write("error",
                string.format("[rest/ws/handlers/messages/grid/build/buy.lua] Ошибка создания здания. user_id: %d, X: %d, Y: %d, build_type: %d, ошибка: %s",
                    user_id, x, y, build_type, tostring(create_err)))
            error(tx_error)
        end

        local ok_lock, lock_err = build_lock(x, y, build_type)

        if not ok_lock then
            tx_error = lock_err or "build.lock_failed"
            logs:write("error",
                string.format("[rest/ws/handlers/messages/grid/build/buy.lua] Ошибка блокировки здания. user_id: %d, X: %d, Y: %d, build_type: %d, ошибка: %s",
                    user_id, x, y, build_type, tostring(lock_err)))
            error(tx_error)
        end
    end

    local ok, err = transaction("rest/ws/handlers/messages/grid/build/buy.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(err)
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/buy.lua] Постройка здания не выполнена. user_id: %s, X: %d, Y: %d, build_type: %d, ошибка: %s",
                tostring(user_id), x, y, build_type, message))
        result.error = message
        return
    end

    local cell = grid_get(x, y)

    if cell then
        messages.send_visible("cell_update", cell, x, y)
    end

    logs:write("info",
        string.format("[rest/ws/handlers/messages/grid/build/buy.lua] Здание построено. user_id: %d, X: %d, Y: %d, build_type: %d",
            user_id, x, y, build_type))
end

return buy