-- game/services/studio/parse_value.lua
local parse_value = function (raw)
    if type(raw) ~= "string" or raw == "" then
        return nil, "studio.param_invalid"
    end

    local first = string.sub(raw, 1, 1)

    if first == '"' then
        local last = string.sub(raw, -1)
        if #raw < 2 or last ~= '"' then
            return nil, "studio.param_invalid"
        end
        local inner = string.sub(raw, 2, -2)
        return (string.gsub(inner, '\\"', '"'))
    end

    if raw == "true" then
        return true
    end

    if raw == "false" then
        return false
    end

    if string.match(raw, "^#%x%x%x%x%x%x$") then
        return raw
    end

    if string.match(raw, "^%-?%d+$") then
        return tonumber(raw)
    end

    if string.match(raw, "^%-?%d+%.%d+$") then
        return tonumber(raw)
    end

    return raw
end

return parse_value