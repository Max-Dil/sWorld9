-- main/libs/cookie.lua
local get = function (header, name)
    if type(header) ~= "string" or header == "" then
        return nil
    end

    for pair in header:gmatch("[^;]+") do
        local key, value = pair:match("^%s*(.-)%s*=%s*(.-)%s*$")

        if key == name and value ~= "" then
            return value
        end
    end

    return nil
end

return get