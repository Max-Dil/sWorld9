-- game/services/user/admin/login_codes/is_code.lua

local is_code = function (code)
    return type(code) == "string"
        and #code == 37
        and code:sub(1, 1) == "A"
        and code:match("^A[%w%-]+$") ~= nil
end

return is_code