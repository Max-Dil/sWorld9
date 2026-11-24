-- services/quests/info.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local defs = require("states.quests.defs")
local grant = require("services.quests.grant")
local daily = require("services.quests.daily")
local state = require("services.quests.state")

local quest_row = function (id, quest_key, level, progress, target, done, is_daily)
    local rewards = defs.reward(quest_key, level, is_daily == 1)
    rewards.special = defs.special_for(quest_key, level)

    return {
        id = id,
        quest_key = quest_key,
        level = level,
        progress = progress,
        target = target,
        done = done,
        is_daily = is_daily,
        rewards = rewards
    }
end

local read_rows = function (user_id, is_daily)
    local stmt, err = sqlite:prepare([[
        SELECT id, quest_key, level, progress, target, done
        FROM user_quests
        WHERE user_id = ? AND is_daily = ?
        ORDER BY id
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/quests/info.lua] Не удалось подготовить запрос квестов. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil
    end

    stmt:bind_values(user_id, is_daily)

    local rows = {}

    for row in stmt:nrows() do
        if type(row.id) == "number" and type(row.quest_key) == "string"
            and defs.quests[row.quest_key] and type(row.level) == "number"
            and type(row.progress) == "number" and type(row.target) == "number" then
            rows[#rows + 1] = quest_row(row.id, row.quest_key, row.level,
                row.progress, row.target, row.done, is_daily) -- TODO: переиспользовать row
        else
            logs:write("warning", string.format(
                "[services/quests/info.lua] Некорректная строка квеста. user_id: %d, id: %s, quest_key: %s",
                    user_id, tostring(row.id), tostring(row.quest_key)))
        end
    end

    return rows
end

local info = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/quests/info.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    local quests
    local dailies
    local next_daily_at
    local tx_error

    local tx_callback = function ()
        local current, get_err = state.get(user_id)

        if not current then
            if get_err ~= "quests.state_not_found" then
                tx_error = get_err or "quests.state_failed"
                error(tx_error)
            end

            local created, create_err = state.create(user_id, os.time())

            if not created then
                tx_error = create_err or "quests.state_failed"
                error(tx_error)
            end
        end

        local ctx = grant.new_context(user_id)

        if not ctx then
            tx_error = "quests.info_failed"
            error(tx_error)
        end

        grant.fill(user_id, ctx)

        local day = daily.day_now()

        if not current or current.daily_day ~= day then
            local granted, daily_err = daily.run_user(user_id, day)

            if not granted then
                tx_error = daily_err or "quests.daily_failed"
                error(tx_error)
            end
        end

        quests = read_rows(user_id, 0)

        if not quests then
            tx_error = "quests.info_failed"
            error(tx_error)
        end

        dailies = read_rows(user_id, 1)

        if not dailies then
            tx_error = "quests.info_failed"
            error(tx_error)
        end

        local now = os.time()
        local midnight = os.time({
---@diagnostic disable-next-line: assign-type-mismatch
            year = tonumber(os.date("%Y", now)),
---@diagnostic disable-next-line: assign-type-mismatch
            month = tonumber(os.date("%m", now)),
            day = tonumber(os.date("%d", now)) + 1,
            hour = 0,
            min = 0,
            sec = 0
        })

        next_daily_at = midnight
    end

    local ok, tx_err = transaction("services/quests/info.lua", tx_callback)

    if not ok then
        logs:write("warning", string.format(
            "[services/quests/info.lua] Не удалось получить квесты. user_id: %d, ошибка: %s",
                user_id, tostring(tx_error or tx_err)))
        return nil, tx_error or "quests.info_failed"
    end

    return {
        quests = quests,
        daily = dailies,
        next_daily_at = next_daily_at
    } -- TODO: проверить что реально нужно возрщаать и нужна ли эта таблица
end

return info