-- game/services/chat/restrict/set.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local set = function (user_id, kind, until_time, admin_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/chat/restrict/set.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    if kind ~= "ban" and kind ~= "mute" then
        logs:write("warning", string.format(
            "[services/chat/restrict/set.lua] Некорректный тип ограничения. user_id: %d, kind: %s",
                user_id, tostring(kind)))
        return nil, "chat.command_usage"
    end

    if type(until_time) ~= "number" or until_time % 1 ~= 0 or until_time < 0 then
        logs:write("warning", string.format(
            "[services/chat/restrict/set.lua] Некорректное время окончания. user_id: %d, until: %s",
                user_id, tostring(until_time)))
        return nil, "chat.command_usage"
    end

    if type(admin_id) ~= "number" or admin_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/chat/restrict/set.lua] Некорректный id администратора. user_id: %d, admin_id: %s",
                user_id, tostring(admin_id)))
        return nil, "admin.access_denied"
    end

    local res, err = sqlite:execute([[
        INSERT INTO chat_restrictions (user_id, kind, until, admin_id, created_at)
        VALUES (?, ?, ?, ?, ?)
        ON CONFLICT (user_id) DO UPDATE SET
            kind = excluded.kind,
            until = excluded.until,
            admin_id = excluded.admin_id,
            created_at = excluded.created_at
    ]],
        user_id,
        kind,
        until_time,
        admin_id,
        os.time())

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/chat/restrict/set.lua] Не удалось сохранить ограничение. user_id: %d, kind: %s, код: %s, ошибка: %s",
                user_id, kind, tostring(res), tostring(err or sqlite:errmsg())))
        return nil, "chat.restrict_failed"
    end

    logs:write("admin", string.format(
        "[services/chat/restrict/set.lua] Ограничение чата установлено. admin_id: %d, user_id: %d, kind: %s, until: %d",
            admin_id, user_id, kind, until_time))

    return true
end

return set
