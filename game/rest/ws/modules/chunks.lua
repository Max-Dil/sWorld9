-- game/rest/ws/modules/chunks.lua
local constants = require("rest.ws.modules.constants")

local chunk_subscribers = {}

local exports = table.new(0, 5)

function exports.subscribe(ws, chunk_key)
    if not chunk_subscribers[chunk_key] then
        chunk_subscribers[chunk_key] = {}
    end
    chunk_subscribers[chunk_key][ws] = true
    ws.loaded_chunks[chunk_key] = true
end

function exports.unsubscribe(ws, chunk_key)
    if chunk_subscribers[chunk_key] then
        chunk_subscribers[chunk_key][ws] = nil

        if next(chunk_subscribers[chunk_key]) == nil then
            chunk_subscribers[chunk_key] = nil
        end
    end

    if ws.loaded_chunks then
        ws.loaded_chunks[chunk_key] = nil
    end
end

function exports.unsubscribe_all(ws)
    if not ws.loaded_chunks then return end

    for chunk_key, _ in pairs(ws.loaded_chunks) do
        if chunk_subscribers[chunk_key] then
            chunk_subscribers[chunk_key][ws] = nil

            if next(chunk_subscribers[chunk_key]) == nil then
                chunk_subscribers[chunk_key] = nil
            end
        end
    end

    table.clear(ws.loaded_chunks)
end

function exports.get_subscribers_by_chunk(chunk_key)
    return chunk_subscribers[chunk_key]
end

function exports.get_subscribers_by_pos(x, y)
    local chunk_x = math.floor(x / constants.CHUNK_SIZE)
    local chunk_y = math.floor(y / constants.CHUNK_SIZE)
    local chunk_key = chunk_x .. "," .. chunk_y

    return chunk_subscribers[chunk_key]
end

return exports