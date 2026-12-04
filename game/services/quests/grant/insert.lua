-- game/services/quests/grant/insert.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local defs = require("states.quests.defs")

local insert = function (user_id, ctx, quest_key, level, is_daily)
    local target = defs.target(quest_key, level)

    if target < 1 then
        return nil
    end

    local res, err = sqlite:execute([[
        INSERT INTO user_quests (user_id, quest_key, level, progress, target, done, notified, is_daily, created_at)
        VALUES (?, ?, ?, 0, ?, 0, 0, ?, ?)
    ]], user_id, quest_key, level, target, is_daily and 1 or 0, os.time())

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/quests/grant/insert.lua] Не удалось выдать квест. user_id: %d, quest_key: %s, level: %d, код: %s, ошибка: %s",
                user_id, quest_key, level, tostring(res), tostring(err or sqlite:errmsg())))
        return nil
    end

    local id = sqlite.db:last_insert_rowid()

    if type(id) ~= "number" then
        logs:write("error", string.format(
            "[services/quests/grant/insert.lua] Не удалось получить id квеста. user_id: %d, quest_key: %s",
                user_id, quest_key))
        return nil
    end

    ctx.active[quest_key] = true

    if defs.quests[quest_key].once then
        ctx.once[quest_key] = true

        res, err = sqlite:execute(
            "INSERT OR IGNORE INTO user_quests_once (user_id, quest_key) VALUES (?, ?)",
                user_id, quest_key)

        if res ~= sqlite.DONE then
            logs:write("error", string.format(
                "[services/quests/grant/insert.lua] Не удалось пометить одноразовый квест. user_id: %d, quest_key: %s, ошибка: %s",
                    user_id, quest_key, tostring(err or sqlite:errmsg())))
        end
    end

    if not is_daily then
        local levels = ctx.used[quest_key]

        if not levels then
            levels = {}
            ctx.used[quest_key] = levels
        end

        levels[level] = true

        res, err = sqlite:execute(
            "INSERT OR IGNORE INTO user_quests_used (user_id, quest_key, level) VALUES (?, ?, ?)",
                user_id, quest_key, level)

        if res ~= sqlite.DONE then
            logs:write("error", string.format(
                "[services/quests/grant/insert.lua] Не удалось сохранить историю квеста. user_id: %d, quest_key: %s, level: %d, ошибка: %s",
                    user_id, quest_key, level, tostring(err or sqlite:errmsg())))
        end
    end

    return id
end

return insert