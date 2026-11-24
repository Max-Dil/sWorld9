-- services/quests/state.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local get = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/quests/state.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    local stmt, err = sqlite:prepare("SELECT daily_day, created_at FROM user_quest_state WHERE user_id = ?")

    if not stmt then
        logs:write("error", string.format(
            "[services/quests/state.lua] Не удалось подготовить запрос. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return {
            daily_day = stmt:get_value(0),
            created_at = stmt:get_value(1)
        } -- TODO: проверить что реально нужно возрщаать и нужна ли эта таблица
    end

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/quests/state.lua] Ошибка чтения состояния. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    return nil, "quests.state_not_found"
end

local create = function (user_id, now)
    local res, err = sqlite:execute([[
        INSERT OR IGNORE INTO user_quest_state (user_id, daily_day, created_at)
        VALUES (?, 0, ?)
    ]], user_id, now)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/quests/state.lua] Не удалось создать состояние. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), tostring(err or sqlite:errmsg())))
        return nil, "quests.state_failed"
    end

    return true
end

local clear = function (user_id)
    local res, err = sqlite:execute("DELETE FROM user_quests WHERE user_id = ?", user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/quests/state.lua] Не удалось удалить квесты. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "quests.reset_failed"
    end

    res, err = sqlite:execute("DELETE FROM user_quests_used WHERE user_id = ?", user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/quests/state.lua] Не удалось удалить историю квестов. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "quests.reset_failed"
    end

    res, err = sqlite:execute("DELETE FROM user_quests_once WHERE user_id = ?", user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/quests/state.lua] Не удалось удалить одноразовые квесты. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "quests.reset_failed"
    end

    res, err = sqlite:execute("UPDATE user_quest_state SET daily_day = 0 WHERE user_id = ?", user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/quests/state.lua] Не удалось сбросить состояние. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "quests.reset_failed"
    end

    return true
end

local exports = {}

exports.get = get
exports.create = create
exports.clear = clear

return exports