local handlers = require("rest.ws.handlers.handlers")
local luaser = require("libs.luaser")
local i18n = require("libs.i18n")
local logs = require("luhtp.logs")
local cjson = require("cjson")

local encoded_errors = {}

local encode_error = function (lang, key)
    local by_lang = encoded_errors[key]
    if not by_lang then
        by_lang = {}
        encoded_errors[key] = by_lang
    end

    local encoded = by_lang[lang]
    if not encoded then
        encoded = luaser.encode({error = i18n.t(lang, key)})
        by_lang[lang] = encoded
    end

    return encoded
end

local result = {}
local handle = function (ws, data)
    local lang = ws.lang or i18n.default
    table.clear(result)

    local request_id, message_type = data.request_id, data.type
    result.request_id = request_id

    if not message_type then
        logs:write("warning",
            string.format("[rest/ws/modules/handle_message.lua] Не удалось найти тип сообщения. ID: %s",
                tostring(request_id)))
        result.error = i18n.t(lang, "ws.type_not_found")
        return result
    end

    result.type = message_type

    local handler = handlers[message_type]

    if not handler then
        logs:write("warning",
            string.format("[rest/ws/modules/handle_message.lua] Не удалось найти обработчик сообщения. Тип: %s, ID: %s",
                tostring(message_type), tostring(request_id)))
        result.error = i18n.t(lang, "ws.handler_not_found")
        return result
    end

    local success, err = pcall(handler, result, data, ws)
    if not success then
        logs:write("error",
            string.format("[rest/ws/modules/handle_message.lua] Ошибка в обработчике сообщения. Json сообщения: %s, Ошибка: %s",
                cjson.encode(data), tostring(err)))
        result.error = i18n.t(lang, "ws.handler_error")
        return result
    end

    return result
end

local handle_message = function(ws, message, host)
    local lang = ws.lang or i18n.default

    local len = #message
    if len > 500 then
        logs:write("warning",
            string.format("[rest/ws/modules/handle_message.lua] Размер сообщения превышает 500 байт, размер: %d, ip: %s",
                len, host))
        return encode_error(lang, "ws.message_too_large")
    end

    local data = luaser.decode(message)
    if not data then
        logs:write("warning",
            string.format("[rest/ws/modules/handle_message.lua] Не удалось декодировать сообщение, сообщение: %s, размер: %d, ip: %s",
                message, len, host))
        return encode_error(lang, "ws.decode_failed")
    end

    logs:write("info",
        string.format("[rest/ws/modules/handle_message.lua] Новое сообщение: %s, ip: %s",
            message, host))

    return luaser.encode(handle(ws, data))
end

return handle_message
