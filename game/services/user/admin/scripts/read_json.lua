-- game/services/user/admin/scripts/read_json.lua
local fs = require("lunet.fs")
local cjson = require("cjson")

local read_json = function (path)
    local fd, err = fs.open(path, "r")
    if not fd then
        return nil, err
    end

    local stat = fs.stat(path)
    local size = stat and stat.size or 0

    local data
    if size > 0 then
        data = fs.read(fd, size)
    end

    fs.close(fd)

    if not data or data == "" then
        return nil, "file is empty"
    end

    local ok, record = pcall(cjson.decode, data)
    if not ok or type(record) ~= "table" then
        return nil, tostring(record)
    end

    return record
end

return read_json