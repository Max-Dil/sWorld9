-- game/services/user/admin/scripts/compare_updated.lua
local compare_updated = function (a, b)
    local ua = a.updated or 0
    local ub = b.updated or 0
    if ua ~= ub then
        return ua > ub
    end
    return a.id < b.id
end

return compare_updated