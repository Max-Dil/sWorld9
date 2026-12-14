-- game/services/grid/build/upgrade_all.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local build_fields = require("services.grid.build.fields.constants")
local cell_fields = require("services.grid.cell.fields.constants")
local build_factory = require("states.build.factory")
local build_buy = require("services.grid.build.buy")
local build_constants = require("services.grid.build.constants")
local build_upgrade = require("services.grid.build.upgrade")
local build_lock = require("services.grid.build.lock")
local transaction = require("services.transaction")

local deposit_column = function (build_type)
    local resources = build_factory[build_type]

    if not resources then
        return nil
    end

    for resource_id in pairs(resources) do
        local column = cell_fields.columns[resource_id]

        if type(column) ~= "string" then
            logs:write("warning",
                string.format("[services/grid/build/upgrade_all.lua] Неизвестный ресурс месторождения. build_type: %d, resource_id: %s",
                    build_type, tostring(resource_id)))
            return nil, "build.type_unknown"
        end

        return column
    end

    return nil
end

local upgrade_one = function (user_id, build_type, x, y, next_level)
    local tx_error
    local tx_callback = function ()
        local ok_buy, buy_err = build_buy(user_id, build_type, next_level, build_constants.upgrade_energy)

        if not ok_buy then
            tx_error = buy_err or "build.upgrade_failed"
            error(tx_error)
        end

        local ok_upgrade, upgrade_err = build_upgrade(x, y)

        if not ok_upgrade then
            tx_error = upgrade_err or "build.upgrade_failed"
            error(tx_error)
        end

        local ok_lock, lock_err = build_lock(x, y, build_type)

        if not ok_lock then
            tx_error = lock_err or "build.lock_failed"
            error(tx_error)
        end
    end

    local ok, err = transaction("services/grid/build/upgrade_all.lua", tx_callback)

    if not ok then
        logs:write("warning",
            string.format("[services/grid/build/upgrade_all.lua] Улучшение здания не выполнено. user_id: %d, build_type: %d, X: %d, Y: %d, ошибка: %s",
                user_id, build_type, x, y, tostring(tx_error or err)))
        return nil, tx_error or "build.upgrade_failed"
    end

    return true
end

local upgrade_all = function (user_id, build_type)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/upgrade_all.lua] user_id должен быть целым числом. user_id: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end

    if type(build_type) ~= "number" or build_type % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/build/upgrade_all.lua] build_type должен быть целым числом. build_type: %s, Тип: %s",
                tostring(build_type), type(build_type)))
        return nil, "build.type_invalid"
    end

    if not build_fields.columns[build_type] then
        logs:write("warning",
            string.format("[services/grid/build/upgrade_all.lua] Неизвестный тип здания. user_id: %d, build_type: %s",
                user_id, tostring(build_type)))
        return nil, "build.type_unknown"
    end

    local deposit, deposit_err = deposit_column(build_type)

    if deposit_err then
        return nil, deposit_err
    end

    local query

    if deposit then
        query = string.format([[
            SELECT x, y, build_level, build_timer, %s AS deposit
            FROM cells
            WHERE user_id = ? AND build_type = ?
        ]], deposit)
    else
        query = [[
            SELECT x, y, build_level, build_timer
            FROM cells
            WHERE user_id = ? AND build_type = ?
        ]]
    end

    local stmt, err = sqlite:prepare(query)

    if not stmt then
        logs:write("error",
            string.format("[services/grid/build/upgrade_all.lua] Ошибка подготовки запроса к бд. user_id: %d, build_type: %d, ошибка: %s",
                user_id, build_type, tostring(err)))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(user_id, build_type)

    local now = os.time()
    local buildings = {}

    for row in stmt:nrows() do
        if type(row.x) == "number" and row.x % 1 == 0
            and type(row.y) == "number" and row.y % 1 == 0
            and type(row.build_level) == "number" and row.build_level % 1 == 0 then
            local is_locked = type(row.build_timer) == "number" and row.build_timer > now
            local is_depleted = row.deposit ~= nil and row.deposit <= 0

            if not is_locked and not is_depleted then
                buildings[#buildings + 1] = {
                    x = row.x,
                    y = row.y,
                    level = row.build_level,
                    deposit = row.deposit or 0
                }
            end
        else
            logs:write("warning",
                string.format("[services/grid/build/upgrade_all.lua] Некорректные данные здания. user_id: %d, build_type: %d, X: %s, Y: %s, уровень: %s",
                    user_id, build_type, tostring(row.x), tostring(row.y), tostring(row.build_level)))
        end
    end

    table.sort(buildings, function (a, b)
        if a.level ~= b.level then
            return a.level < b.level
        end
        return a.deposit > b.deposit
    end)

    local upgraded = {}
    local reason = nil

    for i = 1, #buildings do
        local building = buildings[i]
        local ok, step_err = upgrade_one(user_id, build_type, building.x, building.y, building.level + 1)

        if not ok then
            reason = step_err
            break
        end

        upgraded[#upgraded + 1] = { x = building.x, y = building.y }
    end

    logs:write("info",
        string.format("[services/grid/build/upgrade_all.lua] Массовое улучшение завершено. user_id: %d, build_type: %d, улучшено: %d",
            user_id, build_type, #upgraded))

    return #upgraded, upgraded, reason
end

return upgrade_all