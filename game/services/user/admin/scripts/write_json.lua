-- game/services/user/admin/scripts/write_json.lua
local fs = require("lunet.fs")
local cjson = require("cjson")

local write_json = function (path, record)
    local data = cjson.encode(record)

    local fd, err = fs.open(path, "w")
    if not fd then
        return nil, err
    end

    local written = fs.write(fd, data)
    fs.close(fd)

    if type(written) ~= "number" then
        return nil, tostring(written or "write failed")
    end

    return true
end

return write_json