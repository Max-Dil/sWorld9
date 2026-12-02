-- game/services/bots/name_validate.lua
local validate = function (name)
    if type(name) ~= "string" then
        return nil
    end

    local trimmed = name:match("^%s*(.-)%s*$")

    if #trimmed < 2 or #trimmed > 24 then
        return nil
    end

    for i = 1, #trimmed do
        local byte = trimmed:byte(i)

        if byte < 32 then
            return nil
        end
    end

    if trimmed:lower():sub(-4) == ".bot" then
        return trimmed
    end

    if #trimmed > 20 then
        return nil
    end

    return trimmed .. ".bot"
end

return validate