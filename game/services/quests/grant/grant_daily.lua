-- game/services/quests/grant/grant_daily.lua
local defs = require("states.quests.defs")
local pick_level = require("services.quests.grant.pick_level")
local insert = require("services.quests.grant.insert")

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

return grant_daily