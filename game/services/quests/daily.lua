-- services/quests/daily.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local defs = require("states.quests.defs")
local grant = require("services.quests.grant")
local messages = require("rest.ws.modules.messages")
local ws_constants = require("rest.ws.modules.constants")

local day_now = function ()
    return tonumber(os.date("%Y%m%d"))
end

local average_level = function (user_id)
    local stmt, err = sqlite:prepare(
        "SELECT AVG(level) FROM user_quests WHERE user_id = ? AND is_daily = 0")

    if not stmt then
        logs:write("error", string.format(
            "[services/quests/daily.lua] Не удалось подготовить запрос среднего уровня. user_id: %d, ошибка: %s",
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

local run_user = function (user_id, day)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id == 0 then
        return nil, "user.id_invalid"
    end

    day = day or day_now()

    local state_stmt, state_err = sqlite:prepare(
        "SELECT daily_day FROM user_quest_state WHERE user_id = ?")

    if not state_stmt then
        logs:write("error", string.format(
            "[services/quests/daily.lua] Не удалось подготовить запрос состояния. user_id: %d, ошибка: %s",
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
                "[services/quests/daily.lua] Не удалось удалить прежние ежедневные квесты. user_id: %d, ошибка: %s",
                    user_id, tostring(err or sqlite:errmsg())))
            error(tx_error)
        end

        local ctx = grant.new_context(user_id)

        if not ctx then
            tx_error = "quests.daily_failed"
            error(tx_error)
        end

        grant.fill(user_id, ctx)

        local level = average_level(user_id)

        for _ = 1, defs.DAILY_COUNT do
            if grant.grant_daily(user_id, ctx, level) then
                granted = granted + 1
            end
        end

        res, err = sqlite:execute("UPDATE user_quest_state SET daily_day = ? WHERE user_id = ?", day, user_id)

        if res ~= sqlite.DONE then
            tx_error = "quests.daily_failed"
            logs:write("error", string.format(
                "[services/quests/daily.lua] Не удалось обновить день ежедневных квестов. user_id: %d, day: %d, ошибка: %s",
                    user_id, day, tostring(err or sqlite:errmsg())))
            error(tx_error)
        end
    end

    local ok, tx_err = transaction("services/quests/daily.lua", tx_callback)

    if not ok then
        logs:write("warning", string.format(
            "[services/quests/daily.lua] Ежедневные квесты не выданы. user_id: %d, ошибка: %s",
                user_id, tostring(tx_error or tx_err)))
        return nil, tx_error or "quests.daily_failed"
    end

    if granted > 0 then
        messages.send(user_id, ws_constants.quests_update)

        logs:write("info", string.format(
            "[services/quests/daily.lua] Ежедневные квесты выданы. user_id: %d, день: %d, количество: %d",
                user_id, day, granted))
    end

    return granted
end

local run = function ()
    local day = day_now()

    local stmt, err = sqlite:prepare("SELECT user_id FROM user_quest_state WHERE daily_day != ?")

    if not stmt then
        logs:write("error", string.format(
            "[services/quests/daily.lua] Не удалось подготовить запрос игроков. ошибка: %s",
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
                "[services/quests/daily.lua] Не удалось выдать ежедневные квесты игроку. user_id: %d, ошибка: %s",
                    users[i], tostring(run_err)))
        elseif granted > 0 then
            updated = updated + 1
        end
    end

    logs:write("info", string.format(
        "[services/quests/daily.lua] Выдача ежедневных квестов завершена. день: %d, игроков: %d",
            day, updated))

    return updated
end

local exports = {}

exports.day_now = day_now
exports.run_user = run_user
exports.run = run

return exports