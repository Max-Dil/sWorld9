-- game/services/quests/daily/average_level.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local defs = require("states.quests.defs")

local average_level = function (user_id)
    local stmt, err = sqlite:prepare(
        "SELECT AVG(level) FROM user_quests WHERE user_id = ? AND is_daily = 0")

    if not stmt then
        logs:write("error", string.format(
            "[services/quests/daily/average_level.lua] Не удалось подготовить запрос среднего уровня. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return 1
    end

    stmt:bind_values(user_id)
    stmt:step()

    local value = stmt:get_value(0)

    if type(value) ~= "number" or value < 1 then
        return 1
    end

    local level = math.floor(value + 0.5)

    if level < 1 then
        level = 1
    end

    if level > defs.DAILY_MAX_LEVEL then
        level = defs.DAILY_MAX_LEVEL
    end

    return level
end

return average_level