-- main/services/user/telegram_update.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")

local telegram_update = function (user_id, telegram, tg_chat_id)
    if type(user_id) ~= "number" then
        logs:write("warning", string.format(
            "[services/user/telegram_update.lua] user_id не является числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user_id не является числом"
    end

    if telegram == nil and tg_chat_id == nil then
        logs:write("warning", string.format(
            "[services/user/telegram_update.lua] Не переданы данные для обновления. user_id: %d",
                user_id))
        return nil, "Не переданы данные для обновления"
    end

    if telegram ~= nil and type(telegram) ~= "string" then
        logs:write("warning", string.format(
            "[services/user/telegram_update.lua] telegram не является строкой. user_id: %d, тип: %s",
                user_id, type(telegram)))
        return nil, "telegram должен быть строкой"
    end

    if telegram ~= nil then
        telegram = telegram:gsub("^%s*(.-)%s*$", "%1")
        telegram = telegram:gsub("^@", "")
        if telegram == "" then
            telegram = nil
        elseif telegram:len() > 64 then
            logs:write("warning", string.format(
                "[services/user/telegram_update.lua] telegram слишком длинный. user_id: %d, длина: %d",
                    user_id, telegram:len()))
            return nil, "telegram слишком длинный"
        elseif not telegram:match("^[a-zA-Z0-9_]+$") then
            logs:write("warning", string.format(
                "[services/user/telegram_update.lua] Не валидный telegram. user_id: %d, telegram: %s",
                    user_id, telegram))
            return nil, "Не валидный telegram"
        end
    end

    if tg_chat_id ~= nil and type(tg_chat_id) ~= "number" then
        logs:write("warning", string.format(
            "[services/user/telegram_update.lua] tg_chat_id не является числом. user_id: %d, тип: %s",
                user_id, type(tg_chat_id)))
        return nil, "tg_chat_id должен быть числом"
    end

    if tg_chat_id ~= nil and tg_chat_id <= 0 then
        logs:write("warning", string.format(
            "[services/user/telegram_update.lua] tg_chat_id должен быть положительным. user_id: %d, tg_chat_id: %s",
                user_id, tostring(tg_chat_id)))
        return nil, "tg_chat_id должен быть положительным"
    end

    local row, err, state = postgres:query_one([[
        UPDATE users
        SET telegram = COALESCE($2, telegram),
            tg_chat_id = COALESCE($3, tg_chat_id)
        WHERE id = $1
        RETURNING id, username, telegram, tg_chat_id, is_premium, is_admin, created_at
    ]], user_id, telegram, tg_chat_id)

    if not row then
        if err or state then
            logs:write("error", string.format(
                "[services/user/telegram_update.lua] Ошибка обновления telegram. user_id: %d, error: %s, sqlstate: %s",
                    user_id, tostring(err), tostring(state)))
            return nil, "Не удалось обновить telegram"
        end

        logs:write("warning", string.format(
            "[services/user/telegram_update.lua] Пользователь не найден. user_id: %d",
                user_id))
        return nil, "Пользователь не найден"
    end

    logs:write("info", string.format(
        "[services/user/telegram_update.lua] Telegram данные обновлены. user_id: %d, telegram: %s, tg_chat_id: %s",
            user_id, tostring(telegram), tostring(tg_chat_id)))

    return row
end

return telegram_update
