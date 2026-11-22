-- game/services/user/get.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local get = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/user/get.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    local stmt, err = sqlite:prepare("SELECT * FROM users WHERE id = ?")
    if not stmt then
        logs:write("error", string.format(
            "[services/user/get.lua] Не удалось подготовить запрос. user_id: %d, ошибка: %s",
                user_id, err or sqlite:errmsg()))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        local user = stmt:get_named_values()

        local clan_stmt, clan_err = sqlite:prepare([[
            SELECT clan_id
            FROM clan_members
            WHERE user_id = ? AND role != 'ex'
            LIMIT 1
        ]])

        if not clan_stmt then
            logs:write("error", string.format(
                "[services/user/get.lua] Не удалось подготовить запрос клана. user_id: %d, ошибка: %s",
                    user_id, tostring(clan_err or sqlite:errmsg())))
            return user
        end

        clan_stmt:bind_values(user_id)

        if clan_stmt:step() ~= sqlite.ROW then
            return user
        end

        local clan_id = clan_stmt:get_value(0)

        if type(clan_id) ~= "number" or clan_id % 1 ~= 0 then
            return user
        end

        user.clan_id = clan_id

        local ids_stmt, ids_err = sqlite:prepare([[
            SELECT user_id
            FROM clan_members
            WHERE clan_id = ? AND role != 'ex'
        ]])

        if not ids_stmt then
            logs:write("error", string.format(
                "[services/user/get.lua] Не удалось подготовить запрос состава клана. clan_id: %d, ошибка: %s",
                    clan_id, tostring(ids_err or sqlite:errmsg())))
            return user
        end

        ids_stmt:bind_values(clan_id)

        local ids = {}

        for row in ids_stmt:nrows() do
            if type(row.user_id) == "number" and row.user_id % 1 == 0 then
                ids[#ids + 1] = row.user_id
            end
        end

        user.clan_members = ids

        return user
    elseif res == sqlite.DONE then
        logs:write("warning", string.format(
            "[services/user/get.lua] Данные игрока не найдены. user_id: %d",
                user_id))
        return nil, "common.player_not_found"
    else
        logs:write("error", string.format(
            "[services/user/get.lua] Ошибка при выполнении запроса. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), sqlite:errmsg()))
        return nil, "common.execute_failed"
    end
end

return get