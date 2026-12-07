-- game/services/studio/scene/get.lua
local scene_get = function (scene, x, y)
    return scene.cells[x * 4096 + y]
end

return scene_get