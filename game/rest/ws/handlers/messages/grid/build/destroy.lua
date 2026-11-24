-- game/rest/ws/handlers/messages/grid/build/destroy.lua
local logs = require("luhtp.logs")
local grid_get = require("services.grid.get")
local grid_get_key = require("services.grid.get_key")
local build_get = require("services.grid.build.get")
local build_demolish = require("services.grid.build.demolish")
local build_type_id = require("states.build.type_id")
local user_pay_energy = require("services.user.energy")
local transaction = require("services.transaction")
local messages = require("rest.ws.modules.messages")

local destroy = function (result, data, ws)
    local user_id = ws.user_id
    local x, y = data.x, data.y

    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/destroy.lua] Некорректная позиция x. user_id: %s, X: %s, тип: %s",
                tostring(user_id), tostring(x), type(x)))
        result.error = "common.x_invalid"
        return
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/destroy.lua] Некорректная позиция y. user_id: %s, Y: %s, тип: %s",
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
                string.format("[rest/ws/handlers/messages/grid/build/destroy.lua] Клетка не найдена. user_id: %d, X: %d, Y: %d, ошибка: %s",
                    user_id, x, y, tostring(row_err)))
            error(tx_error)
        end

        if row[1] ~= user_id then
            tx_error = "grid.cell_not_own"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/build/destroy.lua] Клетка не принадлежит игроку. user_id: %d, владелец: %s, X: %d, Y: %d",
                    user_id, tostring(row[1]), x, y))
            error(tx_error)
        end

        local build_timer = row[2]

        if type(build_timer) == "number" and build_timer > os.time() then
            tx_error = "build.cell_locked"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/build/destroy.lua] Здание заблокировано, снос запрещён. user_id: %d, X: %d, Y: %d, build_timer: %d",
                    user_id, x, y, build_timer))
            error(tx_error)
        end

        local build_data, build_err = build_get(x, y)

        if not build_data then
            tx_error = build_err or "build.not_found"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/build/destroy.lua] Здание не найдено. user_id: %d, X: %d, Y: %d, ошибка: %s",
                    user_id, x, y, tostring(build_err)))
            error(tx_error)
        end

        if build_data.build_type == build_type_id.capital then
            tx_error = "build.capital_protected"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/build/destroy.lua] Мэрию нельзя снести. user_id: %d, X: %d, Y: %d",
                    user_id, x, y))
            error(tx_error)
        end

        local ok_energy, energy_err = user_pay_energy(user_id, 1)

        if not ok_energy then
            tx_error = energy_err or "common.not_enough_energy"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/build/destroy.lua] Оплата энергией не выполнена. user_id: %d, X: %d, Y: %d, ошибка: %s",
                    user_id, x, y, tostring(energy_err)))
            error(tx_error)
        end

        local ok_demolish, demolish_err = build_demolish(x, y)

        if not ok_demolish then
            tx_error = demolish_err or "build.demolish_failed"
            logs:write("error",
                string.format("[rest/ws/handlers/messages/grid/build/destroy.lua] Ошибка сноса здания. user_id: %d, X: %d, Y: %d, ошибка: %s",
                    user_id, x, y, tostring(demolish_err)))
            error(tx_error)
        end
    end

    local ok, err = transaction("rest/ws/handlers/messages/grid/build/destroy.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(err)
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/destroy.lua] Снос здания не выполнен. user_id: %s, X: %d, Y: %d, ошибка: %s",
                tostring(user_id), x, y, message))
        result.error = message
        return
    end

    local cell = grid_get(x, y)

    if cell then
        messages.send_visible("cell_update", cell, x, y)
    end

    logs:write("info",
        string.format("[rest/ws/handlers/messages/grid/build/destroy.lua] Снос здания выполнен. user_id: %d, X: %d, Y: %d",
            user_id, x, y))

    result.data = { x = x, y = y } -- TODO: экономим gc, проверить нужны ли вообще эти данные на клиенте
end

return destroy