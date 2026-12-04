-- game/services/quests/grant/pick_level.lua
local defs = require("states.quests.defs")
local available = require("services.quests.grant.available")

local pick_level = function (user_id, ctx, level, is_daily)
    for i = 1, #defs.order do
        local quest_key = defs.order[i]

        if available(user_id, ctx, quest_key, level, is_daily) then
            return quest_key
        end
    end

    return nil
end

return pick_level