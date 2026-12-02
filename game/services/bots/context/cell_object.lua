-- game/services/bots/context/cell_object.lua
local logs = require("luhtp.logs")
local bots_context_constants = require("services.bots.context.constants")

local cell_object = function (row, now)
    if type(row) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/context/cell_object.lua] Строка клетки должна быть таблицей. Тип: %s",
                type(row)))
        return nil, "bots.cell_row_invalid"
    end

    if type(now) ~= "number" or now % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/context/cell_object.lua] Время now должно быть целым числом. Значение: %s, Тип: %s",
                tostring(now), type(now)))
        return nil, "bots.now_invalid"
    end

    local obj = { x = row.x, y = row.y }

    if type(row.user_id) == "number" and row.user_id ~= -1 then
        obj.o = row.user_id
    end

    if type(row.invader_id) == "number" then
        obj.iv = row.invader_id
    end

    if type(row.build_type) == "number" then
        local build_name = bots_context_constants.build_short[row.build_type] or ("b" .. row.build_type)

        obj.b = build_name .. ":" .. tostring(row.build_level or 1)

        if type(row.build_timer) == "number" and row.build_timer > now then
            obj.bt = 1
        end
    end

    if type(row.army_type) == "number" and type(row.army_count) == "number" then
        local unit_name = bots_context_constants.unit_short[row.army_type] or ("u" .. row.army_type)

        obj.a = unit_name .. ":" .. tostring(row.army_count)
    end

    if type(row.army_id) == "number" and row.army_id ~= -1 and row.army_id ~= row.user_id then
        obj.ao = row.army_id
    end

    if type(row.unit_timer) == "number" and row.unit_timer > now then
        obj.ut = 1
    end

    return obj
end

return cell_object