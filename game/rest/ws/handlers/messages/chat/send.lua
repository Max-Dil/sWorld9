-- game/rest/ws/handlers/messages/chat/send.lua
local logs = require("luhtp.logs")
local chat_send = require("services.chat.send")
local chat_command = require("services.chat.command.run")
local messages = require("rest.ws.modules.messages")

local send = function (result, data, ws)
    local user_id = ws.user_id
    local message = data.message

    if type(user_id) ~= "number" then
        logs:write("warning", "[rest/ws/handlers/messages/chat/send.lua] Отсутствует user_id в сессии")
        result.error = "chat.message_invalid"
        return
    end

    if type(message) ~= "string" or message == "" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/chat/send.lua] Некорректный текст сообщения. user_id: %d, тип: %s",
                user_id, type(message)))
        result.error = "chat.message_invalid"
        return
    end

    if #message > 200 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/chat/send.lua] Сообщение слишком длинное. user_id: %d, размер: %d",
                user_id, #message))
        result.error = "chat.message_invalid"
        return
    end

    if message:sub(1, 1) == "/" then
        local admin_id = ws.incognito and ws.original_user_id or ws.user_id

        local cmd_result, cmd_err = chat_command(admin_id, message)

        if not cmd_result then
            logs:write("warning", string.format(
                "[rest/ws/handlers/messages/chat/send.lua] Команда чата не выполнена. admin_id: %d, user_id: %d, ошибка: %s",
                    admin_id, user_id, tostring(cmd_err)))
            result.error = cmd_err or "chat.command_usage"
            return
        end

        if cmd_result.command == "ban" then
            messages.send_all({
                type = "chat_purge",
                data = { sender_id = cmd_result.user_id }
            })
        end

        logs:write("admin", string.format(
            "[rest/ws/handlers/messages/chat/send.lua] Команда чата выполнена. admin_id: %d, user_id: %d, command: %s, target_id: %d, until: %d",
                admin_id, user_id, tostring(cmd_result.command), tostring(cmd_result.user_id), tostring(cmd_result["until"])))

        result.data = cmd_result
        return
    end

    local res, err = chat_send(user_id, message)

    if not res then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/chat/send.lua] Не удалось отправить сообщение. user_id: %d, код: %s",
                user_id, tostring(err)))
        result.error = err or "chat.send_failed"
        return
    end

    result.data = res

    logs:write("info",
        string.format("[rest/ws/handlers/messages/chat/send.lua] Сообщение отправлено в общий чат. user_id: %d",
            user_id))
end

return send