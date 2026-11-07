-- game/rest/ws/modules/handle_message.lua
local handlers = require("rest.ws.handlers.handlers")
local luaser = require("libs.luaser")
local logs = require("luhtp.logs")
local cjson = require("cjson")

local error_len = luaser.encode({error = "Размер сообщения не должен превышать 500 байт"})
local error_encode = luaser.encode({error = "Не удалось декодировать сообщение"})

local result = {}
local handle = function (ws, data)
    table.clear(result)

    local request_id, message_type = data.request_id, data.type
    result.request_id = request_id

    if not message_type then
        logs:write("warning",
            string.format("[rest/ws/modules/handle_message.lua] Не удалось найти тип сообщения. ID: %s",
                tostring(request_id)))
        result.error = "Не удалось найти тип сообщения"
        return result
    end

    result.type = message_type

    local handler = handlers[message_type]

    if not handler then
        logs:write("warning",
            string.format("[rest/ws/modules/handle_message.lua] Не удалось найти обработчик сообщения. Тип: %s, ID: %s",
                tostring(message_type), tostring(request_id)))
        result.error = "Не удалось найти обработчик сообщения"
        return result
    end

    local success, err = pcall(handler, result, data, ws)
    if not success then
        logs:write("error",
            string.format("[rest/ws/modules/handle_message.lua] Ошибка в обработчике сообщения. Json сообщения: %s, Ошибка: %s",
                cjson.encode(data), tostring(err)))
        result.error = "Ошибка в обработчике"
        return result
    end

    return result
end

local handle_message = function(ws, message, host)
    local len = #message
    if len > 500 then
        logs:write("warning",
            string.format("[rest/ws/modules/handle_message.lua] Размер сообщения превышает 500 байт, размер: %d, ip: %s",
                len, host))
        return error_len
    end

    local data = luaser.decode(message)
    if not data then
        logs:write("warning",
            string.format("[rest/ws/modules/handle_message.lua] Не удалось декодировать сообщение, сообщение: %s, размер: %d, ip: %s",
                message, len, host))
        return error_encode
    end

    logs:write("info",
        string.format("[rest/ws/modules/handle_message.lua] Новое сообщение: %s, ip: %s",
            message, host))

    return luaser.encode(handle(ws, data))
end

return handle_message