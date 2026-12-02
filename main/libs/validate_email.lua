-- main/libs/validate_email.lua
local s_lower = string.lower

local MAX_EMAIL_LENGTH = 254
local MAX_LOCAL_LENGTH = 64
local MAX_DOMAIN_LENGTH = 253

local normalize = function (email)
    if type(email) ~= "string" then
        return nil, "user.email_not_string"
    end

    email = email:gsub("^%s*(.-)%s*$", "%1")

    if email == "" then
        return nil, "user.email_required"
    end

    if #email > MAX_EMAIL_LENGTH then
        return nil, "user.email_too_long"
    end

    local local_part, domain = email:match("^([%w%._%+%-]+)@([%w%.%-]+)$")

    if not local_part or not domain then
        return nil, "user.email_invalid"
    end

    if #local_part > MAX_LOCAL_LENGTH or #domain > MAX_DOMAIN_LENGTH then
        return nil, "user.email_invalid"
    end

    if local_part:sub(1, 1) == "." or local_part:sub(-1) == "." then
        return nil, "user.email_invalid"
    end

    if local_part:find("..", 1, true) then
        return nil, "user.email_invalid"
    end

    if domain:sub(1, 1) == "." or domain:sub(-1) == "." then
        return nil, "user.email_invalid"
    end

    if domain:find("..", 1, true) then
        return nil, "user.email_invalid"
    end

    local tld = domain:match("%.([%a]+)$")

    if not tld or #tld < 2 then
        return nil, "user.email_invalid"
    end

    return s_lower(email)
end

return normalize