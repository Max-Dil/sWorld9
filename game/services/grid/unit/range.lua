-- game/services/grid/unit/range.lua
local logs = require("luhtp.logs")

local in_range = function (x, y, tx, ty, range)
    if type(x) ~= "number" or x % 1 ~= 0
        or type(y) ~= "number" or y % 1 ~= 0
        or type(tx) ~= "number" or tx % 1 ~= 0
        or type(ty) ~= "number" or ty % 1 ~= 0
        or type(range) ~= "number" or range % 1 ~= 0 or range < 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/range.lua] Некорректные аргументы проверки дистанции. x: %s, y: %s, tx: %s, ty: %s, range: %s",
                tostring(x), tostring(y), tostring(tx), tostring(ty), tostring(range)))
        return false
    end

    local dx = x - tx
    local dy = y - ty
    local distance_sq = dx * dx + dy * dy

    return distance_sq >= 1 and distance_sq <= range * range
end

return in_range