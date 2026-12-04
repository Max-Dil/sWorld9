-- game/services/quests/grant/available.lua
local defs = require("states.quests.defs")
local eligible = require("services.quests.grant.eligible")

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

return available