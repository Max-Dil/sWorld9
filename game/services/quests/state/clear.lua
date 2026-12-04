-- game/services/quests/state/clear.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local clear = function (user_id)
    local res, err = sqlite:execute("DELETE FROM user_quests WHERE user_id = ?", user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/quests/state/clear.lua] Не удалось удалить квесты. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "quests.reset_failed"
    end

    res, err = sqlite:execute("DELETE FROM user_quests_used WHERE user_id = ?", user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/quests/state/clear.lua] Не удалось удалить историю квестов. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "quests.reset_failed"
    end

    res, err = sqlite:execute("DELETE FROM user_quests_once WHERE user_id = ?", user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/quests/state/clear.lua] Не удалось удалить одноразовые квесты. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "quests.reset_failed"
    end

    res, err = sqlite:execute("UPDATE user_quest_state SET daily_day = 0 WHERE user_id = ?", user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/quests/state/clear.lua] Не удалось сбросить состояние. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "quests.reset_failed"
    end

    return true
end

return clear