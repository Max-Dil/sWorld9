-- game/services/quests/state/get.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local get = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id == 0 then
        logs:write("warning", string.format(
            "[services/quests/state/get.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    local stmt, err = sqlite:prepare("SELECT daily_day FROM user_quest_state WHERE user_id = ?")

    if not stmt then
        logs:write("error", string.format(
            "[services/quests/state/get.lua] Не удалось подготовить запрос. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return stmt:get_value(0)
    end

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/quests/state/get.lua] Ошибка чтения состояния. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    return nil, "quests.state_not_found"
end

return get