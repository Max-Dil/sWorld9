-- game/services/quests/daily/run_user.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local defs = require("states.quests.defs")
local grant_fill = require("services.quests.grant.fill")
local grant_grant_daily = require("services.quests.grant.grant_daily")
local grant_new_context = require("services.quests.grant.new_context")
local messages = require("rest.ws.modules.messages")
local ws_constants = require("rest.ws.modules.constants")
local day_now = require("services.quests.daily.day_now")
local average_level = require("services.quests.daily.average_level")

local run_user = function (user_id, day)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id == 0 then
        return nil, "user.id_invalid"
    end

    day = day or day_now()

    local state_stmt, state_err = sqlite:prepare(
        "SELECT daily_day FROM user_quest_state WHERE user_id = ?")

    if not state_stmt then
        logs:write("error", string.format(
            "[services/quests/daily/run_user.lua] Не удалось подготовить запрос состояния. user_id: %d, ошибка: %s",
                user_id, tostring(state_err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    state_stmt:bind_values(user_id)

    if state_stmt:step() ~= sqlite.ROW then
        return nil, "quests.state_not_found"
    end

    if state_stmt:get_value(0) == day then
        return 0
    end

    local granted = 0
    local tx_error

    local tx_callback = function ()
        local res, err = sqlite:execute("DELETE FROM user_quests WHERE user_id = ? AND is_daily = 1", user_id)

        if res ~= sqlite.DONE then
            tx_error = "quests.daily_failed"
            logs:write("error", string.format(
                "[services/quests/daily/run_user.lua] Не удалось удалить прежние ежедневные квесты. user_id: %d, ошибка: %s",
                    user_id, tostring(err or sqlite:errmsg())))
            error(tx_error)
        end

        local ctx = grant_new_context(user_id)

        if not ctx then
            tx_error = "quests.daily_failed"
            error(tx_error)
        end

        grant_fill(user_id, ctx)

        local level = average_level(user_id)

        for _ = 1, defs.DAILY_COUNT do
            if grant_grant_daily(user_id, ctx, level) then
                granted = granted + 1
            end
        end

        res, err = sqlite:execute("UPDATE user_quest_state SET daily_day = ? WHERE user_id = ?", day, user_id)

        if res ~= sqlite.DONE then
            tx_error = "quests.daily_failed"
            logs:write("error", string.format(
                "[services/quests/daily/run_user.lua] Не удалось обновить день ежедневных квестов. user_id: %d, day: %d, ошибка: %s",
                    user_id, day, tostring(err or sqlite:errmsg())))
            error(tx_error)
        end
    end

    local ok, tx_err = transaction("services/quests/daily.lua", tx_callback)

    if not ok then
        logs:write("warning", string.format(
            "[services/quests/daily/run_user.lua] Ежедневные квесты не выданы. user_id: %d, ошибка: %s",
                user_id, tostring(tx_error or tx_err)))
        return nil, tx_error or "quests.daily_failed"
    end

    if granted > 0 then
        messages.send(user_id, ws_constants.quests_update)

        logs:write("info", string.format(
            "[services/quests/daily/run_user.lua] Ежедневные квесты выданы. user_id: %d, день: %d, количество: %d",
                user_id, day, granted))
    end

    return granted
end

return run_user