-- game/services/bots/good/read_chunk.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local sqlite = require("db.sqlite.sqlite")
local good_constants = require("services.bots.good.constants")

local read_chunk = function (user_id, action)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/good/read_chunk.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return false, "bots.id_invalid"
    end

    if type(action) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/good/read_chunk.lua] Инструмент read_chunk отклонён. user_id: %d, причина: bot.coord_invalid",
                user_id))
        return false, "bot.coord_invalid"
    end

    local chunk_x = action.chunk_x
    local chunk_y = action.chunk_y

    if type(chunk_x) ~= "number" or chunk_x % 1 ~= 0 or math.abs(chunk_x) > good_constants.max_coord or type(chunk_y) ~= "number" or chunk_y % 1 ~= 0 or math.abs(chunk_y) > good_constants.max_coord then
        logs:write("warning",
            string.format("[services/bots/good/read_chunk.lua] Инструмент read_chunk отклонён. user_id: %d, chunk_x: %s, chunk_y: %s, причина: bot.coord_invalid",
                user_id, tostring(chunk_x), tostring(chunk_y)))
        return false, "bot.coord_invalid"
    end

    local min_x = chunk_x * good_constants.chunk_size
    local min_y = chunk_y * good_constants.chunk_size
    local max_x = min_x + good_constants.chunk_size - 1
    local max_y = min_y + good_constants.chunk_size - 1

    local stmt, err = sqlite:prepare([[
        SELECT x, y, user_id, invader_id, build_type, build_level, army_id, army_type, army_count
        FROM cells
        WHERE x >= ? AND x <= ? AND y >= ? AND y <= ?
        ORDER BY y, x
        LIMIT ?
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/bots/good/read_chunk.lua] Не удалось подготовить чтение чанка. chunk_x: %d, chunk_y: %d, ошибка: %s",
                chunk_x, chunk_y, tostring(err or sqlite:errmsg())))
        return false, "common.prepare_failed"
    end

    stmt:bind_values(min_x, max_x, min_y, max_y, good_constants.max_chunk_cells + 1)

    local cells = {}
    local truncated = false

    for row in stmt:nrows() do
        if #cells >= good_constants.max_chunk_cells then
            truncated = true
            break
        end

        cells[#cells + 1] = {
            x = row.x,
            y = row.y,
            user_id = row.user_id,
            invader_id = row.invader_id,
            build_type = row.build_type,
            build_level = row.build_level,
            army_id = row.army_id,
            army_type = row.army_type,
            army_count = row.army_count
        }
    end

    local payload = {
        chunk_x = chunk_x,
        chunk_y = chunk_y,
        truncated = truncated,
        cells = cells
    }

    local ok, encoded = pcall(cjson.encode, payload)

    if not ok or type(encoded) ~= "string" then
        logs:write("error",
            string.format("[services/bots/good/read_chunk.lua] Не удалось закодировать чанк для бота. chunk_x: %d, chunk_y: %d, ошибка: %s",
                chunk_x, chunk_y, tostring(encoded)))
        return false, "bots.encode_failed"
    end

    return true, encoded
end

return read_chunk