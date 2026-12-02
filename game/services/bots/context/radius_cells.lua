-- game/services/bots/context/radius_cells.lua
local logs = require("luhtp.logs")
local bots_context_select_cells = require("services.bots.context.select_cells")

local radius_cells = function (own, captured, radius)
    if type(own) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/context/radius_cells.lua] Список own должен быть таблицей. Тип: %s",
                type(own)))
        return nil, "bots.own_cells_invalid"
    end

    if type(captured) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/context/radius_cells.lua] Список captured должен быть таблицей. Тип: %s",
                type(captured)))
        return nil, "bots.captured_cells_invalid"
    end

    if type(radius) ~= "number" or radius % 1 ~= 0 or radius < 0 then
        logs:write("warning",
            string.format("[services/bots/context/radius_cells.lua] Радиус должен быть неотрицательным целым числом. Радиус: %s, Тип: %s",
                tostring(radius), type(radius)))
        return nil, "bots.radius_invalid"
    end

    local min_x = nil
    local max_x = nil
    local min_y = nil
    local max_y = nil

    for i = 1, #own do
        local cell = own[i]

        if cell.invader_id == nil then
            local cx = cell.x
            local cy = cell.y

            if not min_x then
                min_x = cx
                max_x = cx
                min_y = cy
                max_y = cy
            else
                if cx < min_x then min_x = cx end
                if cx > max_x then max_x = cx end
                if cy < min_y then min_y = cy end
                if cy > max_y then max_y = cy end
            end
        end
    end

    for i = 1, #captured do
        local cell = captured[i]
        local cx = cell.x
        local cy = cell.y

        if not min_x then
            min_x = cx
            max_x = cx
            min_y = cy
            max_y = cy
        else
            if cx < min_x then min_x = cx end
            if cx > max_x then max_x = cx end
            if cy < min_y then min_y = cy end
            if cy > max_y then max_y = cy end
        end
    end

    if not min_x then
        return {}
    end

    local offset_x = min_x - radius
    local offset_y = min_y - radius
    local bound_max_x = max_x + radius
    local bound_max_y = max_y + radius
    local width = bound_max_x - offset_x + 1
    local radius_sq = radius * radius
    local marked = {}

    for i = 1, #own do
        local cell = own[i]

        if cell.invader_id == nil then
            local cx = cell.x - offset_x
            local cy = cell.y - offset_y

            for dx = -radius, radius do
                local dx_sq = dx * dx
                local base_x = cx + dx + 1

                for dy = -radius, radius do
                    if dx_sq + dy * dy <= radius_sq then
                        marked[(cy + dy) * width + base_x] = true
                    end
                end
            end
        end
    end

    for i = 1, #captured do
        local cell = captured[i]
        local cx = cell.x - offset_x
        local cy = cell.y - offset_y

        for dx = -radius, radius do
            local dx_sq = dx * dx
            local base_x = cx + dx + 1

            for dy = -radius, radius do
                if dx_sq + dy * dy <= radius_sq then
                    marked[(cy + dy) * width + base_x] = true
                end
            end
        end
    end

    local sql = [[
        SELECT x, y, user_id, invader_id, build_type, build_level, build_timer,
            army_id, army_type, army_count, unit_timer
        FROM cells
        WHERE x BETWEEN ? AND ? AND y BETWEEN ? AND ?
    ]]

    local rows, rows_err = bots_context_select_cells(sql, { offset_x, bound_max_x, offset_y, bound_max_y })

    if not rows then
        logs:write("error",
            string.format("[services/bots/context/radius_cells.lua] Не удалось получить клетки в радиусе. Ошибка: %s",
                tostring(rows_err)))
        return nil, rows_err
    end

    local result = {}

    for i = 1, #rows do
        local row = rows[i]

        if marked[(row.y - offset_y) * width + (row.x - offset_x) + 1] then
            result[#result + 1] = row
        end
    end

    return result
end

return radius_cells