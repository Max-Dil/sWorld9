-- game/libs/loader.lua
local cjson = require("cjson")

local cache = {}
local loader = function (name)
    if cache[name] then
        return cache[name]
    end
    local file = io.open("conf/" .. name .. ".json", "r")
    if file then
        local data = file:read("*a")
        local config = cjson.decode(data)
        cache[name] = config
        file:close()
        return config
    end
end

return loader