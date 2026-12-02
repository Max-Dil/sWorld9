-- main/libs/json_body.lua
local cjson = require("cjson")

local read_json = function (req)
    if type(req) ~= "table" then
        return nil
    end

    if type(req.body) ~= "string" or req.body == "" then
        return nil
    end

    local ok, data = pcall(cjson.decode, req.body)

    if not ok or type(data) ~= "table" then
        return nil
    end

    return data
end

return read_json