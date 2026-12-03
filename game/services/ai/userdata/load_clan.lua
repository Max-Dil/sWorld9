-- game/services/ai/userdata/load_clan.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local load_clan = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/userdata/load_clan.lua] Некорректный id игрока. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "ai.userdata_failed"
    end

    local stmt, err = sqlite:prepare([[
        SELECT c.name, cm.role, cm.contribution
        FROM clan_members cm
        JOIN clans c ON c.id = cm.clan_id
        WHERE cm.user_id = ? AND cm.role != 'ex'
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/ai/userdata/load_clan.lua] Не удалось подготовить запрос клана. User_ID: %d, Ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "ai.userdata_failed"
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        local name = stmt:get_value(0)
        local role = stmt:get_value(1)
        local contribution = stmt:get_value(2)

        if type(name) == "string" and type(contribution) == "number" then
            return {
                name = name,
                role = role,
                contribution = contribution
            }
        end

        logs:write("warning",
            string.format("[services/ai/userdata/load_clan.lua] Некорректная запись клана. User_ID: %d",
                user_id))
        return nil
    elseif res == sqlite.DONE then
        return nil
    end

    logs:write("error",
        string.format("[services/ai/userdata/load_clan.lua] Ошибка чтения клана. User_ID: %d, Код: %s, Ошибка: %s",
            user_id, tostring(res), tostring(sqlite:errmsg())))
    return nil, "ai.userdata_failed"
end

return load_clan