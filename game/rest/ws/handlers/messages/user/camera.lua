-- game/rest/ws/handlers/messages/user/camera.lua
local logs = require("luhtp.logs")
local websocket = require("luhtp.ws")
local luaser = require("libs.luaser")
local grid_chunk = require("services.grid.chunk")
local chunks = require("rest.ws.modules.chunks")
local constants = require("rest.ws.modules.constants")

local WORLD_CHUNK_SIZE = constants.CHUNK_SIZE * constants.PIXEL_SIZE
local BUFFER_CHUNKS = 2

local MIN_SCALE = 0.2
local MAX_SCALE = 10
local MAX_SIZE = 4000
local MAX_OFFSET = 1000000000

local load_visible_chunks = function (ws)
    local visible_left = -ws.x / ws.scale
    local visible_right = (ws.width  - ws.x) / ws.scale
    local visible_top = -ws.y / ws.scale
    local visible_bottom = (ws.height - ws.y) / ws.scale

    local chunk_min_x = math.floor(visible_left / WORLD_CHUNK_SIZE)
    local chunk_max_x = math.floor(visible_right / WORLD_CHUNK_SIZE)
    local chunk_min_y = math.floor(visible_top / WORLD_CHUNK_SIZE)
    local chunk_max_y = math.floor(visible_bottom / WORLD_CHUNK_SIZE)

    local visible_chunk_keys = {}
    local cells, l_cells = {}, 0

    for chunk_x = chunk_min_x - BUFFER_CHUNKS, chunk_max_x + BUFFER_CHUNKS do
        for chunk_y = chunk_min_y - BUFFER_CHUNKS, chunk_max_y + BUFFER_CHUNKS do
            local chunk_key = chunk_x .. "," .. chunk_y
            visible_chunk_keys[chunk_key] = true

            if not ws.loaded_chunks[chunk_key] then
                local x_min = chunk_x * constants.CHUNK_SIZE
                local x_max = (chunk_x + 1) * constants.CHUNK_SIZE - 1
                local y_min = chunk_y * constants.CHUNK_SIZE
                local y_max = (chunk_y + 1) * constants.CHUNK_SIZE - 1

                local chunk_cells = grid_chunk(x_min, x_max, y_min, y_max)
                if chunk_cells and #chunk_cells > 0 then
                    l_cells = l_cells + 1
                    cells[l_cells] = chunk_cells
                end

                chunks.subscribe(ws, chunk_key)
            end
        end
    end

    if l_cells > 0 then
        ws:send(websocket.BINARY, luaser.encode({
            type = "chunks_update",
            data = cells
        }))
    end

    local keys, l_keys = {}, 0

    for chunk_key in pairs(ws.loaded_chunks) do
        if not visible_chunk_keys[chunk_key] then
            l_keys = l_keys + 1
            keys[l_keys] = chunk_key
            chunks.unsubscribe(ws, chunk_key)
        end
    end

    if l_keys > 0 then
        ws:send(websocket.BINARY, luaser.encode({
            type = "chunks_remove",
            data = keys
        }))
    end
end

local camera = function (result, data, ws)
    local x, y, scale, width, height = data.x, data.y, data.scale, data.width, data.height

    if
        type(x) ~= "number" or x ~= x or math.abs(x) > MAX_OFFSET
        or type(y) ~= "number" or y ~= y or math.abs(y) > MAX_OFFSET
        or type(scale) ~= "number" or scale ~= scale
        or type(width) ~= "number" or width ~= width
        or type(height) ~= "number" or height ~= height
    then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/user/camera.lua] Некорректные данные камеры. x: %s, y: %s, scale: %s, width: %s, height: %s, user_id: %s",
                tostring(x), tostring(y), tostring(scale), tostring(width), tostring(height), tostring(ws.user_id)))
        result.error = "user.camera_invalid"
        return
    end

    ws.x = x
    ws.y = y
    ws.scale = math.max(MIN_SCALE, math.min(scale, MAX_SCALE))
    ws.width = math.max(1, math.min(width, MAX_SIZE))
    ws.height = math.max(1, math.min(height, MAX_SIZE))

    load_visible_chunks(ws)

    logs:write("info",
        string.format("[rest/ws/handlers/messages/user/camera.lua] Камера обновлена. user_id: %s, X: %s, Y: %s, scale: %s",
            tostring(ws.user_id), tostring(x), tostring(y), tostring(ws.scale)))

    result.not_send = true
end

return camera