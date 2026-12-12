-- game/services/telegram/send.lua
local httpc = require("httpc")
local cjson = require("cjson")
local logs = require("luhtp.logs")
local constants = require("services.telegram.constants")
local enabled = require("services.telegram.enabled")
local get_url = require("services.telegram.get_url")
local get_timeout = require("services.telegram.get_timeout")
local text_length = require("services.telegram.text_length")

local send = function (chat_id, text)
    if type(chat_id) ~= "number" or chat_id % 1 ~= 0 or chat_id == 0 then
        logs:write("warning",
            string.format("[services/telegram/send.lua] Некорректный chat_id. chat_id: %s, тип: %s",
                tostring(chat_id), type(chat_id)))
        return nil, "telegram.chat_id_invalid"
    end

    if type(text) ~= "string" or text == "" then
        logs:write("warning",
            string.format("[services/telegram/send.lua] Некорректный текст сообщения. chat_id: %d, тип: %s",
                chat_id, type(text)))
        return nil, "telegram.text_invalid"
    end

    local length = text_length(text)

    if length > constants.MAX_TEXT_LENGTH then
        logs:write("warning",
            string.format("[services/telegram/send.lua] Текст сообщения слишком длинный. chat_id: %d, символов: %d",
                chat_id, length))
        return nil, "telegram.text_too_long"
    end

    if not enabled() then
        return true
    end

    local url = get_url()

    if not url then
        logs:write("error",
            "[services/telegram/send.lua] Не задан TELEGRAM_URL, отправка сообщения невозможна")
        return nil, "telegram.not_configured"
    end

    local body, encode_err = cjson.encode({
        chat_id = chat_id,
        text = text
    })

    if not body then
        logs:write("error",
            string.format("[services/telegram/send.lua] Ошибка кодирования запроса. chat_id: %d, ошибка: %s",
                chat_id, tostring(encode_err)))
        return nil, "telegram.send_failed"
    end

    local response, err = httpc.request({
        url = url .. "/api/send",
        method = "POST",
        headers = { ["Content-Type"] = "application/json" },
        body = body,
        timeout_ms = get_timeout(),
        max_body_bytes = constants.MAX_RESPONSE_BYTES
    })

    if not response then
        logs:write("error",
            string.format("[services/telegram/send.lua] Сервис telegram недоступен. chat_id: %d, ошибка: %s",
                chat_id, tostring(err)))
        return nil, "telegram.send_failed"
    end

    if response.status ~= 200 then
        logs:write("error",
            string.format("[services/telegram/send.lua] Сервис telegram вернул ошибку. chat_id: %d, статус: %s",
                chat_id, tostring(response.status)))
        return nil, "telegram.send_failed"
    end

    logs:write("info",
        string.format("[services/telegram/send.lua] Сообщение отправлено. chat_id: %d",
            chat_id))

    return true
end

return send