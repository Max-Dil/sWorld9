-- game/services/quests/grant/pick_lowest.lua
local defs = require("states.quests.defs")
local pick_level = require("services.quests.grant.pick_level")

local pick_lowest = function (user_id, ctx, is_daily)
    for level = 1, defs.MAX_LEVEL do
        local quest_key = pick_level(user_id, ctx, level, is_daily)

        if quest_key then
            return quest_key, level
        end
    end

    return nil
end

return pick_lowest