-- game/services/quests/grant/fill.lua
local defs = require("states.quests.defs")
local pick_lowest = require("services.quests.grant.pick_lowest")
local insert = require("services.quests.grant.insert")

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

return fill