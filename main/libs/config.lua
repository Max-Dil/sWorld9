-- main/libs/config.lua
local config = {}

local get = function (name)
    return os.getenv(name)
end

local get_number = function (name)
    local value = os.getenv(name)
    if value == nil or value == "" then
        return nil
    end
    return tonumber(value)
end

local get_bool = function (name)
    local value = os.getenv(name)
    if value == nil or value == "" then
        return nil
    end
    return value == "true" or value == "1" or value == "yes" or value == "on"
end

config.get = get
config.get_number = get_number
config.get_bool = get_bool

return config