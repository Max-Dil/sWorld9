-- main/services/user/set_flags.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")
local user_constants = require("services.user.constants")

local set_flags = function (user_id, is_admin, is_premium, premium_months)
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

    if premium_months ~= nil and (type(premium_months) ~= "number" or premium_months % 1 ~= 0
        or premium_months < user_constants.PREMIUM_MIN_MONTHS
        or premium_months > user_constants.PREMIUM_MAX_MONTHS) then
        logs:write("warning",
            string.format("[main/services/user/set_flags.lua] Не валидное количество месяцев премиума. user_id: %d, months: %s, тип: %s",
                user_id, tostring(premium_months), type(premium_months)))
        return nil, "user.premium_months_invalid"
    end

    if is_premium == true and premium_months == nil then
        logs:write("warning",
            string.format("[main/services/user/set_flags.lua] Премиум выдаётся только на срок, месяцы не переданы. user_id: %d",
                user_id))
        return nil, "user.premium_months_required"
    end

    if is_premium ~= true and premium_months ~= nil then
        logs:write("warning",
            string.format("[main/services/user/set_flags.lua] Месяцы премиума переданы без выдачи премиума. user_id: %d, months: %d",
                user_id, premium_months))
        return nil, "user.premium_months_without_grant"
    end

    if is_admin == nil and is_premium == nil then
        logs:write("warning", "[main/services/user/set_flags.lua] Не переданы флаги для обновления")
        return nil, "user.flags_required"
    end

    local row, err, state = postgres:query_one([[
        UPDATE users
        SET is_admin = COALESCE($2::boolean, is_admin),
            is_premium = CASE
                WHEN $3::boolean IS NULL THEN is_premium
                WHEN $3::boolean THEN TRUE
                ELSE FALSE
            END,
            premium_until = CASE
                WHEN $3::boolean IS NULL THEN premium_until
                WHEN $3::boolean THEN GREATEST(COALESCE(premium_until, now()), now()) + make_interval(months => $4::integer)
                ELSE NULL
            END
        WHERE id = $1
        RETURNING id, username, telegram, tg_chat_id, is_premium,
            EXTRACT(EPOCH FROM premium_until)::BIGINT AS premium_until,
            is_admin, created_at
    ]], user_id, is_admin, is_premium, premium_months)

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
        string.format("[main/services/user/set_flags.lua] Флаги обновлены. user_id: %d, is_admin: %s, is_premium: %s, months: %s, premium_until: %s",
            user_id, tostring(row.is_admin), tostring(row.is_premium), tostring(premium_months), tostring(row.premium_until)))

    return row
end

return set_flags