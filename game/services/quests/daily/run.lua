-- game/services/quests/daily/run.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local day_now = require("services.quests.daily.day_now")
local run_user = require("services.quests.daily.run_user")

local run = function ()
    local day = day_now()

    local stmt, err = sqlite:prepare("SELECT user_id FROM user_quest_state WHERE daily_day != ?")

    if not stmt then
        logs:write("error", string.format(
            "[services/quests/daily/run.lua] Не удалось подготовить запрос игроков. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(day)

    local users = {}

    for row in stmt:nrows() do
        if type(row.user_id) == "number" and row.user_id % 1 == 0 then
            users[#users + 1] = row.user_id
        end
    end

    local updated = 0

    for i = 1, #users do
        local granted, run_err = run_user(users[i], day)

        if not granted then
            logs:write("warning", string.format(
                "[services/quests/daily/run.lua] Не удалось выдать ежедневные квесты игроку. user_id: %d, ошибка: %s",
                    users[i], tostring(run_err)))
        elseif granted > 0 then
            updated = updated + 1
        end
    end

    logs:write("info", string.format(
        "[services/quests/daily/run.lua] Выдача ежедневных квестов завершена. день: %d, игроков: %d",
            day, updated))

    return updated
end

return run