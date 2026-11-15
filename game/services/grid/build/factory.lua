-- game/services/grid/build/factory.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local grid_set_key = require("services.grid.set_key")
local user_set_key = require("services.user.set_key")
local transaction = require("services.transaction")
local build_factory = require("states.build.factory")
local cell_fields = require("services.grid.cell.fields")
local user_fields = require("services.user.fields")

local row_aliases = {}

for resource_id, column in pairs(cell_fields.columns) do
    row_aliases[resource_id] = "user_" .. column
end

local mine_resource = function (row, x, y, user_id, build_level, resource_id, amounts)
    local field = cell_fields.columns[resource_id]
    local user_field = row_aliases[resource_id]
    local cell_sub = cell_fields.sub[resource_id]
    local user_add = user_fields.add[resource_id]

    if type(field) ~= "string" or type(user_field) ~= "string"
        or type(cell_sub) ~= "string" or type(user_add) ~= "string" then
        logs:write("warning", string.format(
            "[services/grid/build/factory.lua] Неизвестный ресурс для здания. x: %d, y: %d, resource_id: %s",
                x, y, tostring(resource_id)))
        return false
    end

    if type(amounts) ~= "table"
        or type(amounts[build_level]) ~= "number"
        or amounts[build_level] < 1 then
        logs:write("warning", string.format(
            "[services/grid/build/factory.lua] Нет значения добычи для уровня здания. x: %d, y: %d, build_level: %d, resource_id: %s",
                x, y, build_level, tostring(resource_id)))
        return false
    end

    local amount = amounts[build_level]
    local deposit = row[field]
    local user_value = row[user_field]
    local limit = row.limit_resources

    if type(deposit) ~= "number" or deposit < 0 then
        logs:write("warning", string.format(
            "[services/grid/build/factory.lua] Некорректное месторождение клетки. x: %d, y: %d, %s: %s",
                x, y, field, tostring(deposit)))
        return false
    end

    if type(user_value) ~= "number" or user_value < 0 then
        logs:write("warning", string.format(
            "[services/grid/build/factory.lua] Некорректное значение ресурса игрока. x: %d, y: %d, user_id: %d, %s: %s",
                x, y, user_id, user_field, tostring(user_value)))
        return false
    end

    if type(limit) ~= "number" or limit < 0 then
        logs:write("warning", string.format(
            "[services/grid/build/factory.lua] Некорректный лимит ресурсов игрока. x: %d, y: %d, user_id: %d, limit_resources: %s",
                x, y, user_id, tostring(limit)))
        return false
    end

    local mined = amount

    if mined > deposit then
        mined = deposit
    end

    local space = limit - user_value

    if mined > space then
        mined = space
    end

    if mined <= 0 then
        return false
    end

    local tx_error
    local tx_callback = function ()
        local ok_cell, cell_err = grid_set_key(x, y, cell_sub, { mined })

        if not ok_cell then
            tx_error = cell_err or "grid.update_failed"
            error(tx_error)
        end

        local ok_user, user_err = user_set_key(user_id, user_add, { mined })

        if not ok_user then
            tx_error = user_err or "user.update_failed"
            error(tx_error)
        end
    end

    local ok, tx_err = transaction("services/grid/build/factory.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/grid/build/factory.lua] Ошибка добычи ресурсов. x: %d, y: %d, user_id: %d, %s: %d, mined: %d, ошибка: %s",
                x, y, user_id, field, deposit, mined, tostring(tx_error or tx_err)))
        return false
    end

    return true
end

local factory = function ()
    local stmt, err = sqlite:prepare([[
        SELECT
            cells.x,
            cells.y,
            cells.user_id,
            cells.build_type,
            cells.build_level,
            cells.wood,
            cells.stone,
            cells.iron,
            cells.gold,
            users.wood AS user_wood,
            users.stone AS user_stone,
            users.iron AS user_iron,
            users.gold AS user_gold,
            users.limit_resources
        FROM cells
        LEFT JOIN users ON users.id = cells.user_id
        WHERE cells.build_type IS NOT NULL
            AND cells.build_timer IS NULL
            AND cells.user_id IS NOT NULL
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/grid/build/factory.lua] Не удалось подготовить запрос. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    local rows = {}

    for row in stmt:nrows() do
        rows[#rows + 1] = row
    end

    local cells = {}
    local user_set = {}
    local users = {}

    for i = 1, #rows do
        local row = rows[i]
        local x = row.x
        local y = row.y
        local user_id = row.user_id
        local build_type = row.build_type
        local build_level = row.build_level
        local resources = type(build_type) == "number" and build_factory[build_type] or nil

        if type(x) ~= "number" or x % 1 ~= 0
            or type(y) ~= "number" or y % 1 ~= 0 then
            logs:write("warning", string.format(
                "[services/grid/build/factory.lua] Некорректные координаты клетки. x: %s, y: %s",
                    tostring(x), tostring(y)))
        elseif type(user_id) ~= "number" or user_id % 1 ~= 0 then
            logs:write("warning", string.format(
                "[services/grid/build/factory.lua] Некорректный id владельца клетки. x: %s, y: %s, user_id: %s",
                    tostring(x), tostring(y), tostring(user_id)))
        elseif type(resources) == "table" then
            if type(build_level) ~= "number" or build_level % 1 ~= 0 or build_level < 1 then
                logs:write("warning", string.format(
                    "[services/grid/build/factory.lua] Некорректный уровень здания. x: %s, y: %s, build_level: %s",
                        tostring(x), tostring(y), tostring(build_level)))
            else
                local mined_total = 0

                for resource_id, amounts in pairs(resources) do
                    if mine_resource(row, x, y, user_id, build_level, resource_id, amounts) then
                        mined_total = mined_total + 1
                    end
                end

                if mined_total > 0 then
                    cells[#cells + 1] = { x = x, y = y }

                    if not user_set[user_id] then
                        user_set[user_id] = true
                        users[#users + 1] = user_id
                    end
                end
            end
        end
    end

    logs:write("info", string.format(
        "[services/grid/build/factory.lua] Добыча ресурсов завершена. клеток: %d, игроков: %d",
            #cells, #users))

    return cells, users
end

return factory