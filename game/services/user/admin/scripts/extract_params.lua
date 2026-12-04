-- game/services/user/admin/scripts/extract_params.lua
local extract_params = function (code)
    local seen = {}
    local names = {}
    local count = 0

    for name in string.gmatch(code, "params%.([%a_][%w_]*)") do
        if not seen[name] then
            seen[name] = true
            count = count + 1
            names[count] = name
        end
    end

    for name in string.gmatch(code, 'params%["([%a_][%w_]*)"%]') do
        if not seen[name] then
            seen[name] = true
            count = count + 1
            names[count] = name
        end
    end

    return names
end

return extract_params