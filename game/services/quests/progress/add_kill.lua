-- game/services/quests/progress/add_kill.lua
local defs = require("states.quests.defs")
local add = require("services.quests.progress.add")

local add_kill = function (user_id, army_type, amount)
    add(user_id, "destroy_units", amount)

    local key = defs.destroy_quest_by_type[army_type]

    if key then
        add(user_id, key, amount)
    end
end

return add_kill