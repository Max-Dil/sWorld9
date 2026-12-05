-- game/services/user/update_auth.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local set_key = require("services.user.set_key")

local update_auth = function (user_id, telegram, tg_chat_id, is_admin, is_premium, username, premium_until)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/user/update_auth.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    if username ~= nil and type(username) ~= "string" then
        logs:write("warning", string.format(
            "[services/user/update_auth.lua] username не является строкой. user_id: %d, тип: %s",
                user_id, type(username)))
        return nil, "user.username_invalid"
    end

    if telegram ~= nil and type(telegram) ~= "string" then
        logs:write("warning", string.format(
            "[services/user/update_auth.lua] telegram не является строкой. user_id: %d, тип: %s",
                user_id, type(telegram)))
        return nil, "user.telegram_not_string"
    end

    if tg_chat_id ~= nil and (type(tg_chat_id) ~= "number" or tg_chat_id % 1 ~= 0) then
        logs:write("warning", string.format(
            "[services/user/update_auth.lua] tg_chat_id не является целым числом. user_id: %d, тип: %s",
                user_id, type(tg_chat_id)))
        return nil, "user.tg_chat_id_invalid"
    end

    if type(is_admin) ~= "boolean" then
        logs:write("warning", string.format(
            "[services/user/update_auth.lua] is_admin не является булевым значением. user_id: %d, тип: %s",
                user_id, type(is_admin)))
        return nil, "user.is_admin_invalid"
    end

    if type(is_premium) ~= "boolean" then
        logs:write("warning", string.format(
            "[services/user/update_auth.lua] is_premuim не является булевым значением. user_id: %d, тип: %s",
                user_id, type(is_premium)))
        return nil, "user.is_premium_invalid"
    end

    if premium_until ~= nil and (type(premium_until) ~= "number" or premium_until % 1 ~= 0) then
        logs:write("warning", string.format(
            "[services/user/update_auth.lua] premium_until не является целым числом. user_id: %d, тип: %s",
                user_id, type(premium_until)))
        return nil, "user.premium_until_invalid"
    end

    local ok, err = set_key(user_id, "telegram = ?, tg_chat_id = ?, is_admin = ?, is_premium = ?, username = ?, premium_until = ?, last_active_at = ?", {
        telegram,
        tg_chat_id,
        is_admin and 1 or 0,
        is_premium and 1 or 0,
        username,
        premium_until,
        os.time()
    }, 7)

    if not ok then
        logs:write("error", string.format(
            "[services/user/update_auth.lua] Не удалось обновить данные. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, err or "user.update_failed"
    end

    if sqlite:changes() == 0 then
        logs:write("warning", string.format(
            "[services/user/update_auth.lua] Игрок не найден в бд, данные не обновлены. user_id: %d",
                user_id))
    end

    logs:write("info", string.format(
        "[services/user/update_auth.lua] Данные пользователя обновлены. user_id: %d, telegram: %s, tg_chat_id: %s, is_admin: %s, is_premium: %s, premium_until: %s, username: %s, last_active_at: %d",
            user_id, tostring(telegram), tostring(tg_chat_id), tostring(is_admin), tostring(is_premium), tostring(premium_until), tostring(username), os.time()))

    return true
end

return update_auth