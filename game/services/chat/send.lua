-- game/services/chat/send.lua
local logs = require("luhtp.logs")
local config = require("libs.config")
local sqlite = require("db.sqlite.sqlite")
local messages = require("rest.ws.modules.messages")
local ws_constants = require("rest.ws.modules.constants")
local chat_cleanup = require("services.chat.cleanup")
local restrict_check = require("services.chat.restrict.check")
local profanity = require("libs.profanity")
local quest_progress_add = require("services.quests.progress.add")
local user_get_key = require("services.user.get_key")

local get_cooldown = function ()
    local cooldown = config.get_number("CHAT_SEND_COOLDOWN") or 2

    if type(cooldown) ~= "number" or cooldown < 0 or cooldown > 60 then
        cooldown = 2
    end

    return cooldown
end

local check_cooldown = function (user_id, cooldown)
    local stmt, err = sqlite:prepare([[
        SELECT created_at
        FROM chat_messages
        WHERE sender_id = ?
        ORDER BY id DESC
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/chat/send.lua] Не удалось подготовить запрос проверки кулдауна. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "chat.send_failed"
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        local last_at = stmt:get_value(0)

        if type(last_at) == "number" then
            local passed = os.time() - last_at

            if passed < cooldown then
                logs:write("warning", string.format(
                    "[services/chat/send.lua] Слишком частая отправка. user_id: %d, прошло: %d с, кулдаун: %d с",
                        user_id, passed, cooldown))
                return nil, "chat.cooldown"
            end
        end

        return true
    elseif res == sqlite.DONE then
        return true
    else
        logs:write("error", string.format(
            "[services/chat/send.lua] Ошибка чтения кулдауна. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "chat.send_failed"
    end
end

local get_sender = function (user_id)
    local row, err = user_get_key(user_id, "username, color", true)

    if not row then
        logs:write("error", string.format(
            "[services/chat/send.lua] Не удалось получить отправителя. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, "#FFFFFF"
    end

    local username = row[1]
    local color = row[2]

    if type(username) ~= "string" then
        username = nil
    end

    if type(color) ~= "string" or #color == 0 or #color > 32 then
        color = "#FFFFFF"
    end

    return username, color
end

local insert_message = function (user_id, message, msg_type, created_at)
    local res, err = sqlite:execute([[
        INSERT INTO chat_messages (sender_id, message, type, created_at)
        VALUES (?, ?, ?, ?)
    ]],
        user_id,
        message,
        msg_type,
        created_at)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/chat/send.lua] Не удалось вставить сообщение. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), tostring(err or sqlite:errmsg())))
        return nil, "chat.send_failed"
    end

    local message_id = sqlite.db:last_insert_rowid()

    if type(message_id) ~= "number" then
        logs:write("error",
            string.format("[services/chat/send.lua] Не удалось получить id сообщения"))
        return nil, "chat.send_failed"
    end

    return message_id
end

local push_message = function (message_id, user_id, sender_name, sender_color, message, msg_type, created_at)
    messages.send_all({
        type = (msg_type == "system") and "chat_system" or "chat_message",
        data = {
            id = message_id,
            sender_id = user_id,
            sender_name = sender_name,
            sender_color = sender_color,
            message = message,
            created_at = created_at
        }
    })
end

local send = function (user_id, message, msg_type)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/chat/send.lua] Некорректный id отправителя. user_id: %s",
                tostring(user_id)))
        return nil, "chat.message_invalid"
    end

    if msg_type ~= "user" and msg_type ~= "system" then
        msg_type = "user"
    end

    if type(message) ~= "string" or message == "" then
        logs:write("warning", string.format(
            "[services/chat/send.lua] Некорректный текст сообщения. user_id: %d, тип: %s",
                user_id, type(message)))
        return nil, "chat.message_invalid"
    end

    if #message > 200 then
        logs:write("warning", string.format(
            "[services/chat/send.lua] Сообщение слишком длинное. user_id: %d, размер: %d",
                user_id, #message))
        return nil, "chat.message_invalid"
    end

    local kind, restrict_err = restrict_check(user_id)

    if not kind and restrict_err then
        return nil, restrict_err
    end

    if kind == "ban" then
        logs:write("warning", string.format(
            "[services/chat/send.lua] Игрок забанен в чате. user_id: %d",
                user_id))
        return nil, "chat.banned"
    elseif kind == "mute" then
        logs:write("warning", string.format(
            "[services/chat/send.lua] Игрок в муте чата. user_id: %d",
                user_id))
        return nil, "chat.muted"
    end

    local cooldown = get_cooldown()

    if msg_type == "user" and cooldown > 0 then
        local ok_cooldown, cooldown_err = check_cooldown(user_id, cooldown)

        if not ok_cooldown then
            return nil, cooldown_err
        end
    end

    local filtered, hits = profanity.filter(message)

    if type(filtered) ~= "string" or filtered == "" then
        logs:write("warning", string.format(
            "[services/chat/send.lua] Не удалось отфильтровать сообщение. user_id: %d",
                user_id))
        return nil, "chat.message_invalid"
    end

    message = filtered

    if hits > 0 then
        logs:write("info", string.format(
            "[services/chat/send.lua] Сработал фильтр мата. user_id: %d, замен: %d",
                user_id, hits))
    end

    local sender_name, sender_color = get_sender(user_id)

    local created_at = os.time()

    local message_id, insert_err = insert_message(user_id, message, msg_type, created_at)

    if not message_id then
        return nil, insert_err
    end

    push_message(message_id, user_id, sender_name, sender_color, message, msg_type, created_at)

    if message_id % 100 == 0 then
        chat_cleanup()
    end

    logs:write("info", string.format(
        "[services/chat/send.lua] Сообщение отправлено. user_id: %d, message_id: %d, длина: %d",
            user_id, message_id, #message))

    quest_progress_add(user_id, "global_chat", 1)

    messages.send(user_id, ws_constants.user_get_data)

    return message_id
end

return send