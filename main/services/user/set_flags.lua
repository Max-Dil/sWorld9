-- main/services/user/set_flags.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")

local set_flags = function (user_id, is_admin, is_premium)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[main/services/user/set_flags.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    if is_admin ~= nil and type(is_admin) ~= "boolean" then
        logs:write("warning",
            string.format("[main/services/user/set_flags.lua] Не валидный is_admin. user_id: %d, тип: %s",
                user_id, type(is_admin)))
        return nil, "user.flags_invalid_admin"
    end

    if is_premium ~= nil and type(is_premium) ~= "boolean" then
        logs:write("warning",
            string.format("[main/services/user/set_flags.lua] Не валидный is_premium. user_id: %d, тип: %s",
                user_id, type(is_premium)))
        return nil, "user.flags_invalid_premium"
    end

    if is_admin == nil and is_premium == nil then
        logs:write("warning", "[main/services/user/set_flags.lua] Не переданы флаги для обновления")
        return nil, "user.flags_required"
    end

    local row, err, state = postgres:query_one([[
        UPDATE users
        SET is_admin = COALESCE($2, is_admin),
            is_premium = COALESCE($3, is_premium)
        WHERE id = $1
        RETURNING id, username, telegram, tg_chat_id, is_premium, is_admin, created_at
    ]], user_id, is_admin, is_premium)

    if not row then
        if err or state then
            logs:write("error",
                string.format("[main/services/user/set_flags.lua] Ошибка обновления флагов. user_id: %d, error: %s, sqlstate: %s",
                    user_id, tostring(err), tostring(state)))
            return nil, "user.flags_update_failed"
        end

        logs:write("warning",
            string.format("[main/services/user/set_flags.lua] Пользователь не найден. user_id: %d",
                user_id))
        return nil, "user.not_found"
    end

    logs:write("info",
        string.format("[main/services/user/set_flags.lua] Флаги обновлены. user_id: %d, is_admin: %s, is_premium: %s",
            user_id, tostring(row.is_admin), tostring(row.is_premium)))

    return row
end

return set_flags