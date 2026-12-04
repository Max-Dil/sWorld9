-- game/services/quests/state/create.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local create = function (user_id, now)
    local res, err = sqlite:execute([[
        INSERT OR IGNORE INTO user_quest_state (user_id, daily_day, created_at)
        VALUES (?, 0, ?)
    ]], user_id, now)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/quests/state/create.lua] Не удалось создать состояние. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), tostring(err or sqlite:errmsg())))
        return nil, "quests.state_failed"
    end

    return true
end

return create