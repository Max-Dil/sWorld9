-- game/services/user/get.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local get = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/user/get.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT
            u.*,
            cm.clan_id AS clan_id,
            (
                SELECT GROUP_CONCAT(cm2.user_id)
                FROM clan_members cm2
                WHERE cm2.clan_id = cm.clan_id AND cm2.role != 'ex'
            ) AS clan_members
        FROM users u
        LEFT JOIN clan_members cm
            ON cm.user_id = u.id AND cm.role != 'ex'
        WHERE u.id = ?
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/user/get.lua] Не удалось подготовить запрос. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        local user = stmt:get_named_values()

        if type(user.clan_id) == "number" and user.clan_id % 1 == 0 then
            local raw_members = user.clan_members
            local ids = {}

            if type(raw_members) == "string" then
                local num = 0
                local has_digit = false

                for i = 1, #raw_members do
                    local b = string.byte(raw_members, i)
                    if b >= 48 and b <= 57 then
                        num = num * 10 + (b - 48)
                        has_digit = true
                    elseif b == 44 and has_digit then
                        ids[#ids + 1] = num
                        num = 0
                        has_digit = false
                    end
                end

                if has_digit then
                    ids[#ids + 1] = num
                end
            end

            user.clan_members = ids
        else
            user.clan_id = nil
            user.clan_members = nil
        end

        return user
    elseif res == sqlite.DONE then
        logs:write("warning",
            string.format("[services/user/get.lua] Данные игрока не найдены. user_id: %d",
                user_id))
        return nil, "common.player_not_found"
    else
        logs:write("error",
            string.format("[services/user/get.lua] Ошибка при выполнении запроса. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end
end

return get