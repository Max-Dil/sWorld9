-- game/services/bots/context/append_cells.lua
local logs = require("luhtp.logs")
local bots_context_cell_object = require("services.bots.context.cell_object")
local bots_context_add_player = require("services.bots.context.add_player")

local append_cells = function (cell_list, cell_keys, rows, max_cells, now, players, player_ids)
    if type(cell_list) ~= "table" or type(cell_keys) ~= "table" or type(rows) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/context/append_cells.lua] Некорректные таблицы клеток. List: %s, Keys: %s, Rows: %s",
                type(cell_list), type(cell_keys), type(rows)))
        return nil, "bots.cells_invalid"
    end

    if type(max_cells) ~= "number" or max_cells % 1 ~= 0 or max_cells < 0 then
        logs:write("warning",
            string.format("[services/bots/context/append_cells.lua] Некорректный лимит клеток. Max: %s, Тип: %s",
                tostring(max_cells), type(max_cells)))
        return nil, "bots.max_cells_invalid"
    end

    if type(now) ~= "number" or now % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/context/append_cells.lua] Время now должно быть целым числом. Значение: %s, Тип: %s",
                tostring(now), type(now)))
        return nil, "bots.now_invalid"
    end

    if type(players) ~= "table" or type(player_ids) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/context/append_cells.lua] Некорректные таблицы игроков. Players: %s, IDs: %s",
                type(players), type(player_ids)))
        return nil, "bots.players_invalid"
    end

    local count = #cell_list

    if count >= max_cells then
        return true
    end

    for i = 1, #rows do
        if count >= max_cells then
            break
        end

        local row = rows[i]
        local rx = row.x
        local ry = row.y
        local col = cell_keys[rx]

        if not col or not col[ry] then
            local obj, obj_err = bots_context_cell_object(row, now)

            if obj then
                if not col then
                    col = {}
                    cell_keys[rx] = col
                end

                col[ry] = true
                count = count + 1
                cell_list[count] = obj
                bots_context_add_player(players, player_ids, row.user_id)
                bots_context_add_player(players, player_ids, row.invader_id)
                bots_context_add_player(players, player_ids, row.army_id)
            else
                logs:write("error",
                    string.format("[services/bots/context/append_cells.lua] Не удалось сериализовать клетку. X: %s, Y: %s, Ошибка: %s",
                        tostring(rx), tostring(ry), tostring(obj_err)))
            end
        end
    end

    return true
end

return append_cells