-- main/libs/mask_email.lua
local mask_email = function (email)
    if type(email) ~= "string" or email == "" then
        return nil
    end

    local at = email:find("@", 1, true)

    if not at or at == 1 or at == #email then
        return "***"
    end

    return email:sub(1, 1) .. "***" .. email:sub(at)
end

return mask_email