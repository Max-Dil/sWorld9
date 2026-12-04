-- game/services/clans/progress/quest_row.lua
local resource_type_id = require("states.resource.type_id")
local resource_id_type = require("states.resource.id_type")
local constants = require("services.clans.progress.constants")
local scale = require("services.clans.progress.scale")

local quest_row = function (quest_key, level, progress)
    local factor = scale(level)
    local base_reward = constants.REWARDS[quest_key]
    local rewards = {}

    for resource_id = 0, resource_type_id.gold do
        local name = resource_id_type[resource_id]
        rewards[name] = math.floor((base_reward[name] or 0) * factor)
    end

    return {
        quest_key = quest_key,
        level = level,
        requirement = math.floor((constants.REQUIREMENTS[quest_key] or 0) * factor),
        progress = progress,
        energy = factor,
        rewards = rewards
    }
end

return quest_row