-- game/services/studio/scene/set.lua
local scene_set = function (scene, x, y, cell)
    scene.cells[x * 4096 + y] = cell
    return cell
end

return scene_set