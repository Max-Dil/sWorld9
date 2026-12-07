-- game/services/studio/color.lua
local constants = require("services.studio.constants")

local color_for = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        return constants.neutral_color
    end
    if user_id == constants.neutral_user_id then
        return constants.neutral_color
    end
    local palette = constants.palette
    local index = user_id % #palette + 1
    return palette[index]
end

return color_for