-- game/rest/ws/modules/messages.lua
local luaser = require("libs.luaser")
local chunks = require("rest.ws.modules.chunks")
local constants = require("rest.ws.modules.constants")
local luhtp = require("luhtp.init")

local clients = {}

local send_data = function (user_id, data)
    local client = clients[user_id]
    if not client then
        return nil
    end
    if type(data) ~= "string" then
        data = luaser.encode(data)
    end
    assert(data, "data not found")
    for i = #client, 1, -1 do
        client[i]:write(luhtp.ws.BINARY, data)
    end
end

local send_all_data = function (data)
    if type(data) ~= "string" then
        data = luaser.encode(data)
    end
    assert(data, "data not found")
    for _, client in pairs(clients) do
        for i = #client, 1, -1 do
            client[i]:write(luhtp.ws.BINARY, data)
        end
    end
end

local CACHE_MESSAGE = table.new(0, 2)
local send_visible_data = function (chunk_key)
    local subscribers = chunks.get_subscribers_by_chunk(chunk_key)

    if not subscribers then
        return
    end

    local response = luaser.encode(CACHE_MESSAGE)
    assert(response, "response not found")
    for ws, _ in pairs(subscribers) do
        ws:write(luhtp.ws.BINARY, response)
    end
end

local function send(user_id, data)
    return pcall(send_data, user_id, data)
end

local function send_all(data)
    return pcall(send_all_data, data)
end

local function send_visible(msg_type, data, x, y)
    if type(data) == "table" then
        x, y = data.x or x, data.y or y
    end
    if not x or not y then
        return
    end
    CACHE_MESSAGE.type = msg_type
    CACHE_MESSAGE.data = data

    local chunk_x = math.floor(x / constants.CHUNK_SIZE)
    local chunk_y = math.floor(y / constants.CHUNK_SIZE)
    local chunk_key = chunk_x .. "," .. chunk_y

    local success, err = pcall(send_visible_data, chunk_key)

    table.clear(CACHE_MESSAGE)

    return success, err
end

local function new_client(ws, user_id)
    if not clients[user_id] then
        clients[user_id] = {}
    end
    table.insert(clients[user_id], ws)
end

local function close_client(ws, user_id)
    chunks.unsubscribe_all(ws)

    local client = clients[user_id]
    if not client then
        return nil
    end

    for i = #client, 1, -1 do
        if ws == client[i] then
            table.remove(client, i)
            break
        end
    end

    if #client == 0 then
        clients[user_id] = nil
    end
end

local exports = {}

exports.new_client = new_client
exports.close_client = close_client
exports.send = send
exports.send_all = send_all
exports.send_visible = send_visible

return exports