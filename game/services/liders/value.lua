-- game/services/liders/value.lua
local weights = require("states.liders.weights")
local prices = require("services.liders.prices.constants")
local unit_fields = require("services.grid.unit.fields.constants")

local num = function (value)
    if type(value) == "number" and value > 0 then
        return value
    end

    return 0
end

local value = function (row, buildings_value)
    local total = num(row.count_cells) * weights.W_CELL
        + num(row.captured_territories) * weights.W_CAPTURED
        + num(buildings_value)

    for unit_type, column in pairs(unit_fields.columns) do
        local unit_value = prices.unit_values[unit_type]

        if type(unit_value) == "number" then
            total = total + num(row[column]) * unit_value
        end
    end

    total = total
        + num(row.money) * weights.W_COIN
        + num(row.wood) * weights.W_WOOD
        + num(row.stone) * weights.W_STONE
        + num(row.iron) * weights.W_IRON
        + num(row.gold) * weights.W_GOLD
        + num(row.energy) * weights.W_ENERGY

    if total ~= total or total == math.huge then
        return 0
    end

    return math.floor(total + 0.5)
end

return value