-- game/services/studio/scene/init.lua
local constants = require("services.studio.constants")

local init = function ()
    return {
        cells = {},
        camera = {
            x = constants.world_size / 2,
            y = constants.world_size / 2,
            zoom = constants.default_zoom
        },
        background = constants.default_background,
        at = 0,
        audio = {
            sfx = {},
            music = {}
        }
    }
end

return init