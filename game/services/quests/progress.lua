-- services/quests/progress.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local defs = require("states.quests.defs")
local messages = require("rest.ws.modules.messages")
local ws_constants = require("rest.ws.modules.constants")

local round2 = function (value)
    return math.floor(value * 100 + 0.5) / 100
end

local add = function (user_id, quest_key, amount)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id == 0 then
        return
    end

    if type(quest_key) ~= "string" or defs.quests[quest_key] == nil then
        logs:write("warning", string.format(
            "[services/quests/progress.lua] Неизвестный квест. user_id: %d, quest_key: %s",
                user_id, tostring(quest_key)))
        return
    end

    if type(amount) ~= "number" or amount <= 0 then
        return
    end

    amount = round2(amount)

    if amount <= 0 then
        return
    end

    local stmt, err = sqlite:prepare([[
        SELECT id, level, progress, target, is_daily
        FROM user_quests
        WHERE user_id = ? AND quest_key = ? AND done = 0
        ORDER BY is_daily, id
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/quests/progress.lua] Не удалось подготовить запрос квестов. user_id: %d, quest_key: %s, ошибка: %s",
                user_id, quest_key, tostring(err or sqlite:errmsg())))
        return
    end

    stmt:bind_values(user_id, quest_key)

    local rows = {}

    for row in stmt:nrows() do
        rows[#rows + 1] = row
    end

    if #rows == 0 then
        return
    end

    local completed_key = nil
    local completed_level = 0
    local completed_daily = 0
    local changed = false

    for i = 1, #rows do
        local row = rows[i]
        local id = row.id
        local level = row.level
        local progress = row.progress
        local target = row.target

        if type(id) ~= "number" or type(level) ~= "number" or level < 1
            or type(progress) ~= "number" or progress < 0
            or type(target) ~= "number" or target < 1 then
            logs:write("warning", string.format(
                "[services/quests/progress.lua] Некорректная строка квеста. user_id: %d, quest_key: %s, id: %s",
                    user_id, quest_key, tostring(id)))
        else
            local new_progress = round2(progress + amount)

            if new_progress >= target then
                local res, upd_err = sqlite:execute(
                    "UPDATE user_quests SET progress = ?, done = 1, notified = 1 WHERE id = ? AND done = 0",
                        target, id)

                if res ~= sqlite.DONE or sqlite:changes() ~= 1 then
                    logs:write("error", string.format(
                        "[services/quests/progress.lua] Не удалось отметить квест выполненным. user_id: %d, quest_key: %s, id: %d, код: %s, ошибка: %s",
                            user_id, quest_key, id, tostring(res), tostring(upd_err or sqlite:errmsg())))
                else
                    changed = true

                    if not completed_key then
                        completed_key = quest_key
                        completed_level = level
                        completed_daily = row.is_daily == 1 and 1 or 0
                    end

                    logs:write("info", string.format(
                        "[services/quests/progress.lua] Квест выполнен. user_id: %d, quest_key: %s, level: %d, id: %d",
                            user_id, quest_key, level, id))
                end
            else
                local res, upd_err = sqlite:execute(
                    "UPDATE user_quests SET progress = ? WHERE id = ? AND done = 0",
                        new_progress, id)

                if res ~= sqlite.DONE then
                    logs:write("error", string.format(
                        "[services/quests/progress.lua] Не удалось обновить прогресс квеста. user_id: %d, quest_key: %s, id: %d, код: %s, ошибка: %s",
                            user_id, quest_key, id, tostring(res), tostring(upd_err or sqlite:errmsg())))
                else
                    changed = true
                end
            end
        end
    end

    if completed_key then
        messages.send(user_id, {
            type = "quest_completed",
            data = {
                quest_key = completed_key,
                level = completed_level,
                is_daily = completed_daily
            }
        })
    end

    if changed then
        messages.send(user_id, ws_constants.quests_update)
    end
end

local add_kill = function (user_id, army_type, amount)
    add(user_id, "destroy_units", amount)

    local key = defs.destroy_quest_by_type[army_type]

    if key then
        add(user_id, key, amount)
    end
end

local exports = {}

exports.add = add
exports.add_kill = add_kill

return exports