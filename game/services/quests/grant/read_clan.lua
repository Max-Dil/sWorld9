-- game/services/quests/grant/read_clan.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local read_clan = function (user_id)
    local stmt, err = sqlite:prepare("SELECT 1 FROM clan_members WHERE user_id = ? AND role != 'ex' LIMIT 1")

    if not stmt then
        logs:write("error", string.format(
            "[services/quests/grant/read_clan.lua] Не удалось подготовить запрос клана. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return 1
    end

    if res == sqlite.DONE then
        return 0
    end

    logs:write("error", string.format(
        "[services/quests/grant/read_clan.lua] Ошибка чтения клана. user_id: %d, код: %s",
            user_id, tostring(res)))

    return nil
end

return read_clan