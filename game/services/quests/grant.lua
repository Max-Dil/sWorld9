-- services/quests/grant.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local defs = require("states.quests.defs")

local read_clan = function (user_id)
    local stmt, err = sqlite:prepare("SELECT 1 FROM clan_members WHERE user_id = ? AND role != 'ex' LIMIT 1")

    if not stmt then
        logs:write("error", string.format(
            "[services/quests/grant.lua] Не удалось подготовить запрос клана. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return 1
    end

    if res == sqlite.DONE then
        return 0
    end

    logs:write("error", string.format(
        "[services/quests/grant.lua] Ошибка чтения клана. user_id: %d, код: %s",
            user_id, tostring(res)))

    return nil
end

local read_captured = function (user_id)
    local stmt, err = sqlite:prepare(
        "SELECT 1 FROM cells WHERE user_id = ? AND invader_id IS NOT NULL AND invader_id != ? LIMIT 1")

    if not stmt then
        logs:write("error", string.format(
            "[services/quests/grant.lua] Не удалось подготовить запрос захваченных клеток. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil
    end

    stmt:bind_values(user_id, user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return 1
    end

    if res == sqlite.DONE then
        return 0
    end

    logs:write("error", string.format(
        "[services/quests/grant.lua] Ошибка чтения захваченных клеток. user_id: %d, код: %s",
            user_id, tostring(res)))

    return nil
end

local eligible = function (user_id, ctx, condition)
    if condition == nil then
        return true
    end

    if condition == "in_clan" or condition == "not_in_clan" then
        if ctx.clan == nil then
            ctx.clan = read_clan(user_id)
        end

        if ctx.clan == nil then
            return false
        end

        if condition == "in_clan" then
            return ctx.clan == 1
        end

        return ctx.clan == 0
    end

    if condition == "has_captured" then
        if ctx.captured == nil then
            ctx.captured = read_captured(user_id)
        end

        return ctx.captured == 1
    end

    logs:write("warning", string.format(
        "[services/quests/grant.lua] Неизвестное условие квеста. user_id: %d, condition: %s",
            user_id, tostring(condition)))

    return false
end

local new_context = function (user_id)
    local ctx = {
        active = {},
        once = {},
        used = {},
        regular = 0,
        clan = nil,
        captured = nil
    }

    local stmt, err = sqlite:prepare("SELECT quest_key, is_daily FROM user_quests WHERE user_id = ?")

    if not stmt then
        logs:write("error", string.format(
            "[services/quests/grant.lua] Не удалось подготовить запрос квестов. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil
    end

    stmt:bind_values(user_id)

    for row in stmt:nrows() do
        if type(row.quest_key) == "string" then
            ctx.active[row.quest_key] = true

            if row.is_daily == 0 then
                ctx.regular = ctx.regular + 1
            end
        end
    end

    stmt, err = sqlite:prepare("SELECT quest_key FROM user_quests_once WHERE user_id = ?")

    if not stmt then
        logs:write("error", string.format(
            "[services/quests/grant.lua] Не удалось подготовить запрос одноразовых квестов. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil
    end

    stmt:bind_values(user_id)

    for row in stmt:nrows() do
        if type(row.quest_key) == "string" then
            ctx.once[row.quest_key] = true
        end
    end

    stmt, err = sqlite:prepare("SELECT quest_key, level FROM user_quests_used WHERE user_id = ?")

    if not stmt then
        logs:write("error", string.format(
            "[services/quests/grant.lua] Не удалось подготовить запрос истории квестов. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil
    end

    stmt:bind_values(user_id)

    for row in stmt:nrows() do
        if type(row.quest_key) == "string" and type(row.level) == "number" then
            local levels = ctx.used[row.quest_key]

            if not levels then
                levels = {}
                ctx.used[row.quest_key] = levels
            end

            levels[row.level] = true
        end
    end

    return ctx
end

local available = function (user_id, ctx, quest_key, level, is_daily)
    local def = defs.quests[quest_key]

    if not def or ctx.active[quest_key] or ctx.once[quest_key] then
        return false
    end

    if is_daily and def.once then
        return false
    end

    if not is_daily then
        local levels = ctx.used[quest_key]

        if levels and levels[level] then
            return false
        end
    end

    return eligible(user_id, ctx, def.condition)
end

local pick_level = function (user_id, ctx, level, is_daily)
    for i = 1, #defs.order do
        local quest_key = defs.order[i]

        if available(user_id, ctx, quest_key, level, is_daily) then
            return quest_key
        end
    end

    return nil
end

local pick_lowest = function (user_id, ctx, is_daily)
    for level = 1, defs.MAX_LEVEL do
        local quest_key = pick_level(user_id, ctx, level, is_daily)

        if quest_key then
            return quest_key, level
        end
    end

    return nil
end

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
            "[services/quests/grant.lua] Не удалось выдать квест. user_id: %d, quest_key: %s, level: %d, код: %s, ошибка: %s",
                user_id, quest_key, level, tostring(res), tostring(err or sqlite:errmsg())))
        return nil
    end

    local id = sqlite.db:last_insert_rowid()

    if type(id) ~= "number" then
        logs:write("error", string.format(
            "[services/quests/grant.lua] Не удалось получить id квеста. user_id: %d, quest_key: %s",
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
                "[services/quests/grant.lua] Не удалось пометить одноразовый квест. user_id: %d, quest_key: %s, ошибка: %s",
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
                "[services/quests/grant.lua] Не удалось сохранить историю квеста. user_id: %d, quest_key: %s, level: %d, ошибка: %s",
                    user_id, quest_key, level, tostring(err or sqlite:errmsg())))
        end
    end

    return id
end

local fill = function (user_id, ctx)
    local granted = 0

    while ctx.regular < defs.ACTIVE_COUNT do
        local quest_key, level = pick_lowest(user_id, ctx, false)

        if not quest_key then
            break
        end

        if not insert(user_id, ctx, quest_key, level, false) then
            break
        end

        ctx.regular = ctx.regular + 1
        granted = granted + 1
    end

    return granted
end

local grant_daily = function (user_id, ctx, level)
    if level < 1 then
        level = 1
    end

    if level > defs.DAILY_MAX_LEVEL then
        level = defs.DAILY_MAX_LEVEL
    end

    local quest_key = pick_level(user_id, ctx, level, true)

    if not quest_key then
        for fallback = 1, defs.DAILY_MAX_LEVEL do
            if fallback ~= level then
                quest_key = pick_level(user_id, ctx, fallback, true)

                if quest_key then
                    level = fallback
                    break
                end
            end
        end
    end

    if not quest_key then
        return nil
    end

    return insert(user_id, ctx, quest_key, level, true)
end

local exports = {}

exports.new_context = new_context
exports.fill = fill
exports.grant_daily = grant_daily
exports.eligible = eligible

return exports