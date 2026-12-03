-- main/services/email/reset_verify/normalize.lua
local constants = require("services.email.reset_verify.constants")

local normalize = function (identifier, code)
    if type(identifier) ~= "string" or type(code) ~= "string" then
        return nil, nil
    end

    identifier = identifier:gsub("^%s*(.-)%s*$", "%1")
    code = code:gsub("%s", "")

    if identifier == "" or #identifier > 64 then
        return nil, nil
    end

    if #code ~= constants.CODE_LENGTH or not code:match("^[%w]+$") then
        return nil, nil
    end

    return identifier, code:upper()
end

return normalize