-- game/rest/ws/handlers/messages/grid/build/upgrade.lua
local logs = require("luhtp.logs")
local grid_get = require("services.grid.get")
local grid_get_key = require("services.grid.get_key")
local build_get = require("services.grid.build.get")
local build_buy = require("services.grid.build.buy")
local build_constants = require("services.grid.build.constants")
local build_upgrade = require("services.grid.build.upgrade")
local build_lock = require("services.grid.build.lock")
local build_price_config = require("states.build.price")
local transaction = require("services.transaction")
local messages = require("rest.ws.modules.messages")

local upgrade = function (result, data, ws)
    local user_id = ws.user_id
    local x, y = data.x, data.y

    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/upgrade.lua] Некорректная позиция x. user_id: %s, X: %s, тип: %s",
                tostring(user_id), tostring(x), type(x)))
        result.error = "common.x_invalid"
        return
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/upgrade.lua] Некорректная позиция y. user_id: %s, Y: %s, тип: %s",
                tostring(user_id), tostring(y), type(y)))
        result.error = "common.y_invalid"
        return
    end

    local tx_error
    local tx_callback = function ()
        local row, row_err = grid_get_key(x, y, "user_id, build_timer", true)

        if not row then
            tx_error = row_err or "grid.cell_not_found"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/build/upgrade.lua] Клетка не найдена. user_id: %d, X: %d, Y: %d, ошибка: %s",
                    user_id, x, y, tostring(row_err)))
            error(tx_error)
        end

        if row[1] ~= user_id then
            tx_error = "grid.cell_not_own"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/build/upgrade.lua] Клетка не принадлежит игроку. user_id: %d, владелец: %s, X: %d, Y: %d",
                    user_id, tostring(row[1]), x, y))
            error(tx_error)
        end

        local build_timer = row[2]

        if type(build_timer) == "number" and build_timer > os.time() then
            tx_error = "build.cell_locked"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/build/upgrade.lua] Здание заблокировано. user_id: %d, X: %d, Y: %d, build_timer: %d",
                    user_id, x, y, build_timer))
            error(tx_error)
        end

        local build_data, build_err = build_get(x, y)

        if not build_data then
            tx_error = build_err or "build.not_found"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/build/upgrade.lua] Здание не найдено. user_id: %d, X: %d, Y: %d, ошибка: %s",
                    user_id, x, y, tostring(build_err)))
            error(tx_error)
        end

        local build_type = build_data.build_type
        local build_level = build_data.build_level
        local next_level = build_level + 1

        local type_price = build_price_config[build_type]

        if not type_price or not type_price[next_level] then
            tx_error = "build.max_level"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/build/upgrade.lua] Достигнут максимальный уровень здания. user_id: %d, X: %d, Y: %d, build_type: %d, build_level: %d",
                    user_id, x, y, build_type, build_level))
            error(tx_error)
        end

        local ok_buy, buy_err = build_buy(user_id, build_type, next_level, build_constants.upgrade_energy)

        if not ok_buy then
            tx_error = buy_err or "build.upgrade_failed"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/build/upgrade.lua] Оплата улучшения не выполнена. user_id: %d, X: %d, Y: %d, build_type: %d, next_level: %d, ошибка: %s",
                    user_id, x, y, build_type, next_level, tostring(buy_err)))
            error(tx_error)
        end

        local ok_upgrade, upgrade_err = build_upgrade(x, y)

        if not ok_upgrade then
            tx_error = upgrade_err or "build.upgrade_failed"
            logs:write("error",
                string.format("[rest/ws/handlers/messages/grid/build/upgrade.lua] Ошибка улучшения здания. user_id: %d, X: %d, Y: %d, build_type: %d, next_level: %d, ошибка: %s",
                    user_id, x, y, build_type, next_level, tostring(upgrade_err)))
            error(tx_error)
        end

        local ok_lock, lock_err = build_lock(x, y, build_type)

        if not ok_lock then
            tx_error = lock_err or "build.lock_failed"
            logs:write("error",
                string.format("[rest/ws/handlers/messages/grid/build/upgrade.lua] Ошибка блокировки здания. user_id: %d, X: %d, Y: %d, build_type: %d, next_level: %d, ошибка: %s",
                    user_id, x, y, build_type, next_level, tostring(lock_err)))
            error(tx_error)
        end
    end

    local ok, err = transaction("rest/ws/handlers/messages/grid/build/upgrade.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(err)
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/upgrade.lua] Улучшение здания не выполнено. user_id: %s, X: %d, Y: %d, ошибка: %s",
                tostring(user_id), x, y, message))
        result.error = message
        return
    end

    local cell = grid_get(x, y)

    if cell then
        messages.send_visible("cell_update", cell, x, y)
    end

    logs:write("info",
        string.format("[rest/ws/handlers/messages/grid/build/upgrade.lua] Улучшение здания выполнено. user_id: %d, X: %d, Y: %d",
            user_id, x, y))
end

return upgrade