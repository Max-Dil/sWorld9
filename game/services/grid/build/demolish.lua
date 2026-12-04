-- game/services/grid/build/demolish.lua
local logs = require("luhtp.logs")
local build_check = require("services.grid.build.check")
local build_get = require("services.grid.build.get")
local build_remove = require("services.grid.build.remove")
local build_unlock = require("services.grid.build.unlock")
local build_price = require("services.grid.build.price")
local user_fields = require("services.user.fields.constants")
local user_set_key = require("services.user.set_key")
local transaction = require("services.transaction")
local clans_progress_add = require("services.clans.progress.add")
local quest_progress_add = require("services.quests.progress.add")

local demolish = function (x, y, actor_id)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/demolish.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/demolish.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local is_build_exists = build_check(x, y)

    if not is_build_exists then
        logs:write("warning",
            string.format("[services/grid/build/demolish.lua] Пытались снести несуществующее здание. X: %d, Y: %d",
                x, y))
        return nil, "build.not_found"
    end

    local tx_error
    local tx_callback = function ()
        local build_data, get_err = build_get(x, y)
        if not build_data then
            tx_error = "build.not_found"
            logs:write("error",
                string.format("[services/grid/build/demolish.lua] Ошибка получения данных здания. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(get_err)))
            error(tx_error)
        end

        local user_id = build_data.user_id
        local build_type = build_data.build_type
        local build_level = build_data.build_level

        local refund_clause = {}
        local refund_values = {}

        if type(user_id) == "number" and type(build_type) == "number" and type(build_level) == "number" then
            local price, price_err = build_price(user_id, build_type, build_level)

            if price then
                for resource_id, resource_price in pairs(price) do
                    local clause = user_fields.add[resource_id]
                    local amount = math.floor((tonumber(resource_price) or 0) * 0.1)

                    if clause and amount > 0 then
                        refund_clause[#refund_clause + 1] = clause
                        refund_values[#refund_values + 1] = amount
                    end
                end
            else
                logs:write("warning",
                    string.format("[services/grid/build/demolish.lua] Возврат ресурсов не начислен. user_id: %d, build_type: %d, build_level: %d, X: %d, Y: %d, ошибка: %s",
                        user_id, build_type, build_level, x, y, tostring(price_err)))
            end
        end

        local ok_remove, remove_err = build_remove(x, y)

        if not ok_remove then
            tx_error = remove_err or "build.remove_failed"
            logs:write("error",
                string.format("[services/grid/build/demolish.lua] Ошибка удаления здания. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(remove_err)))
            error(tx_error)
        end

        local ok_unlock, unlock_err = build_unlock(x, y)

        if not ok_unlock then
            tx_error = unlock_err or "build.unlock_failed"
            logs:write("error",
                string.format("[services/grid/build/demolish.lua] Ошибка снятия таймера стройки. X: %d, Y: %d, ошибка: %s",
                    x, y, tostring(unlock_err)))
            error(tx_error)
        end

        if user_id and #refund_values > 0 then
            local ok_refund, refund_err = user_set_key(user_id, table.concat(refund_clause, ", "), refund_values)

            if not ok_refund then
                tx_error = "build.demolish_failed"
                logs:write("error",
                    string.format("[services/grid/build/demolish.lua] Ошибка начисления возврата за здание. user_id: %d, X: %d, Y: %d, ошибка: %s",
                        user_id, x, y, tostring(refund_err)))
                error(tx_error)
            end
        end

        clans_progress_add(actor_id or user_id, "demolish", 1)

        quest_progress_add(actor_id or user_id, "demolish_any", 1)

        logs:write("info",
            string.format("[services/grid/build/demolish.lua] Здание снесено с возвратом %d%% стоимости. user_id: %s, build_type: %s, build_level: %s, X: %d, Y: %d",
                10, tostring(user_id), tostring(build_type), tostring(build_level), x, y))
    end

    local ok, err = transaction("services/grid/build/demolish.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(err)

        logs:write("error",
            string.format("[services/grid/build/demolish.lua] Снос здания не выполнен. Ошибка: %s, X: %d, Y: %d",
                message, x, y))

        return nil, message
    end

    return true
end

return demolish