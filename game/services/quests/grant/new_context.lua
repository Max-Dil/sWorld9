-- game/services/quests/grant/new_context.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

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
            "[services/quests/grant/new_context.lua] Не удалось подготовить запрос квестов. user_id: %d, ошибка: %s",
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
            "[services/quests/grant/new_context.lua] Не удалось подготовить запрос одноразовых квестов. user_id: %d, ошибка: %s",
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
            "[services/quests/grant/new_context.lua] Не удалось подготовить запрос истории квестов. user_id: %d, ошибка: %s",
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

return new_context