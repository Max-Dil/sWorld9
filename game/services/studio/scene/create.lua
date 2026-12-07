-- game/services/studio/scene/create.lua
local constants = require("services.studio.constants")

local create = function (user_id, color, city_name)
    return {
        user_id = user_id,
        invader_id = nil,
        army_id = nil,
        army_type = nil,
        army_count = nil,
        build_type = nil,
        build_level = nil,
        city_name = city_name,
        user_color = color or constants.neutral_color,
        invader_color = nil,
        army_color = nil,
        wood = 0,
        stone = 0,
        iron = 0,
        gold = 0,
        build_timer = nil,
        unit_timer = nil,
        build_timer_ms = nil
    }
end

return create