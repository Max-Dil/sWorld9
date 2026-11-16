-- game/libs/language.lua
local logs = require("luhtp.logs")

local language = function (value)
    if value == nil or value == "" then
        return "en"
    end

    if type(value) ~= "string" or (value ~= "en" and value ~= "ru") then
        logs:write("warning",
            string.format("[libs/language.lua] language должен быть en или ru. language: %s, тип: %s",
                tostring(value), type(value)))
        return nil, "common.language_invalid"
    end

    return value
end

return language