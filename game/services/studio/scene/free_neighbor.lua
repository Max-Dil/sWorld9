-- game/services/studio/scene/free_neighbor.lua
local scene_get = require("services.studio.scene.get")
local constants = require("services.studio.constants")

local OFFSETS = {
    { 1, 0 },
    { -1, 0 },
    { 0, 1 },
    { 0, -1 }
}

local free_neighbor = function (scene, x, y)
    for i = 1, #OFFSETS do
        local nx = x + OFFSETS[i][1]
        local ny = y + OFFSETS[i][2]

        if nx >= 0 and nx < constants.world_size and ny >= 0 and ny < constants.world_size then
            local cell = scene_get(scene, nx, ny)

            if cell == nil then
                return nx, ny
            end
        end
    end

    return nil, nil
end

return free_neighbor