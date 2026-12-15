-- game/services/grid/cell/recovery.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local grid_set_key = require("services.grid.set_key")
local cell_fields = require("services.grid.cell.fields.constants")
local resource_recovery = require("states.resource.recovery")
local resource_type_id = require("states.resource.type_id")
local build_factory = require("states.build.factory")

local extractors = {}

for build_type in pairs(build_factory) do
    extractors[build_type] = true
end

local caps = {
    [resource_type_id.wood] = 5000,
    [resource_type_id.stone] = 4000,
    [resource_type_id.iron] = 3000,
    [resource_type_id.gold] = 2000
}

local resources = {}

for resource_id, cap in pairs(caps) do
    local recovery = resource_recovery[resource_id]
    local column = cell_fields.columns[resource_id]
    local set = cell_fields.set[resource_id]

    if type(column) ~= "string" or type(set) ~= "string" then
        logs:write("error", string.format(
            "[services/grid/cell/recovery.lua] Неизвестный ресурс восстановления. resource_id: %s",
                tostring(resource_id)))
    elseif type(recovery) ~= "number" or recovery <= 0 then
        logs:write("warning", string.format(
            "[services/grid/cell/recovery.lua] Некорректное значение восстановления. resource_id: %s, recovery: %s",
                tostring(resource_id), tostring(recovery)))
    else
        resources[#resources + 1] = {
            column = column,
            set = set,
            cap = cap,
            recovery = recovery
        }
    end
end

local recovery = function ()
    local stmt, err = sqlite:prepare([[
        SELECT x, y, wood, stone, iron, gold, build_type
        FROM cells
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/grid/cell/recovery.lua] Не удалось подготовить запрос. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    local rows = {}

    for row in stmt:nrows() do
        rows[#rows + 1] = row
    end

    local cells = {}

    for i = 1, #rows do
        local row = rows[i]
        local x = row.x
        local y = row.y

        if type(x) ~= "number" or x % 1 ~= 0
            or type(y) ~= "number" or y % 1 ~= 0 then
            logs:write("warning", string.format(
                "[services/grid/cell/recovery.lua] Некорректные координаты клетки. x: %s, y: %s",
                    tostring(x), tostring(y)))
        else
            local valid = true

            for r = 1, #resources do
                local current = row[resources[r].column]

                if type(current) ~= "number" or current < 0 then
                    logs:write("warning", string.format(
                        "[services/grid/cell/recovery.lua] Некорректное месторождение клетки. x: %d, y: %d, %s: %s",
                            x, y, resources[r].column, tostring(current)))
                    valid = false
                end
            end

            local build_type = row.build_type

            if type(build_type) == "number" and extractors[build_type] then
                valid = false
            end

            if valid then
                local fields = {}
                local values = {}

                for r = 1, #resources do
                    local resource = resources[r]
                    local current = row[resource.column]

                    if current < resource.cap then
                        local new_value = current + resource.recovery

                        if new_value > resource.cap then
                            new_value = resource.cap
                        end

                        fields[#fields + 1] = resource.set
                        values[#values + 1] = new_value
                    end
                end

                if #fields > 0 then
                    local updated, set_err = grid_set_key(x, y,
                        table.concat(fields, ", "), values)

                    if not updated then
                        logs:write("error", string.format(
                            "[services/grid/cell/recovery.lua] Не удалось восстановить месторождение. x: %d, y: %d, код: %s",
                                x, y, tostring(set_err)))
                    else
                        cells[#cells + 1] = { x = x, y = y }
                    end
                end
            end
        end
    end

    logs:write("info", string.format(
        "[services/grid/cell/recovery.lua] Восстановление месторождений завершено. клеток: %d",
            #cells))

    return cells
end

return recovery