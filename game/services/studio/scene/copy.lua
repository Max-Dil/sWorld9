-- game/services/studio/scene/copy.lua
local copy = function (cell)
    if cell == nil then
        return nil
    end

    return {
        x = cell.x,
        y = cell.y,
        user_id = cell.user_id,
        invader_id = cell.invader_id,
        army_id = cell.army_id,
        army_type = cell.army_type,
        army_count = cell.army_count,
        build_type = cell.build_type,
        build_level = cell.build_level,
        city_name = cell.city_name,
        user_color = cell.user_color,
        invader_color = cell.invader_color,
        army_color = cell.army_color,
        wood = cell.wood,
        stone = cell.stone,
        iron = cell.iron,
        gold = cell.gold,
        build_timer = cell.build_timer,
        unit_timer = cell.unit_timer,
        build_timer_ms = cell.build_timer_ms
    }
end

return copy