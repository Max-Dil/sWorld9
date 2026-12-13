-- game/rest/ws/modules/handle_message.lua
local handlers = require("rest.ws.handlers.handlers")
local luaser = require("libs.luaser")
local logs = require("luhtp.logs")
local cjson = require("cjson")

local encoded_errors = {}

local MAX_MESSAGE_SIZE = 8192
local ADMIN_MESSAGE_SIZE = 131072

local GUEST_ALLOWED = {
    user_camera = true,
    default_states = true,
    user_exit = true
}

local encode_error = function (key)
    local encoded = encoded_errors[key]
    if not encoded then
        encoded = luaser.encode({error = key})
        encoded_errors[key] = encoded
    end

    return encoded
end

local result = {}
local handle = function (ws, data)
    table.clear(result)

    local request_id, message_type = data.request_id, data.type
    result.request_id = request_id

    if not message_type then
        logs:write("warning",
            string.format("[rest/ws/modules/handle_message.lua] Не удалось найти тип сообщения. ID: %s",
                tostring(request_id)))
        result.error = "ws.type_not_found"
        return result
    end

    result.type = message_type

    if ws.is_guest and not GUEST_ALLOWED[message_type] then
        logs:write("warning",
            string.format("[rest/ws/modules/handle_message.lua] Гость отправил запрещённое сообщение. Тип: %s, user_id: %s, host: %s",
                tostring(message_type), tostring(ws.user_id), tostring(ws.host)))
        result.error = "ws.guest_forbidden"
        return result
    end

    local handler = handlers[message_type]

    if not handler then
        logs:write("warning",
            string.format("[rest/ws/modules/handle_message.lua] Не удалось найти обработчик сообщения. Тип: %s, ID: %s",
                tostring(message_type), tostring(request_id)))
        result.error = "ws.handler_not_found"
        return result
    end

    local success, err = pcall(handler, result, data, ws)
    if not success then
        logs:write("error",
            string.format("[rest/ws/modules/handle_message.lua] Ошибка в обработчике сообщения. Json сообщения: %s, Ошибка: %s",
                cjson.encode(data), tostring(err)))
        result.error = "ws.handler_error"
        return result
    end

    return result
end

local handle_message = function (ws, message, host)
    local len = #message
    local limit = ws.is_admin and ADMIN_MESSAGE_SIZE or MAX_MESSAGE_SIZE

    if len > limit then
        logs:write("warning",
            string.format("[rest/ws/modules/handle_message.lua] Размер сообщения превышает %d байт, размер: %d, ip: %s",
                limit, len, host))
        return encode_error("ws.message_too_large")
    end

    local data = luaser.decode(message)
    if not data then
        logs:write("warning",
            string.format("[rest/ws/modules/handle_message.lua] Не удалось декодировать сообщение, сообщение: %s, размер: %d, ip: %s",
                message, len, host))
        return encode_error("ws.decode_failed")
    end

    logs:write("info",
        string.format("[rest/ws/modules/handle_message.lua] Новое сообщение: %s, ip: %s",
            message, host))

    local result = handle(ws, data)

    if result.not_send then
        return nil
    end

    return luaser.encode(result)
end

return handle_message