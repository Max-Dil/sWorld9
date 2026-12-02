-- game/services/bots/good/read_cell.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local grid_get_key = require("services.grid.get_key")
local good_constants = require("services.bots.good.constants")

local read_cell = function (user_id, action)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/good/read_cell.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return false, "bots.id_invalid"
    end

    if type(action) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/good/read_cell.lua] Инструмент read_cell отклонён. user_id: %d, причина: bot.coord_invalid",
                user_id))
        return false, "bot.coord_invalid"
    end

    local x = action.x
    local y = action.y

    if type(x) ~= "number" or x % 1 ~= 0 or math.abs(x) > good_constants.max_coord or type(y) ~= "number" or y % 1 ~= 0 or math.abs(y) > good_constants.max_coord then
        logs:write("warning",
            string.format("[services/bots/good/read_cell.lua] Инструмент read_cell отклонён. user_id: %d, x: %s, y: %s, причина: bot.coord_invalid",
                user_id, tostring(x), tostring(y)))
        return false, "bot.coord_invalid"
    end

    local row, get_err = grid_get_key(x, y,
        "user_id, invader_id, wood, stone, iron, gold, build_type, build_level, army_id, army_type, army_count", true)

    if not row then
        logs:write("warning",
            string.format("[services/bots/good/read_cell.lua] Не удалось прочитать клетку. user_id: %d, x: %d, y: %d, ошибка: %s",
                user_id, x, y, tostring(get_err)))
        return false, get_err or "grid.cell_not_found"
    end

    local cell = {
        x = x,
        y = y,
        user_id = row[1],
        invader_id = row[2],
        wood = row[3],
        stone = row[4],
        iron = row[5],
        gold = row[6],
        build_type = row[7],
        build_level = row[8],
        army_id = row[9],
        army_type = row[10],
        army_count = row[11]
    }

    local ok, encoded = pcall(cjson.encode, cell)

    if not ok or type(encoded) ~= "string" then
        logs:write("error",
            string.format("[services/bots/good/read_cell.lua] Не удалось закодировать клетку для бота. x: %d, y: %d, ошибка: %s",
                x, y, tostring(encoded)))
        return false, "bots.encode_failed"
    end

    return true, encoded
end

return read_cell