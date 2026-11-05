-- main/rest/middleware/static.lua
local constants = require("luhtp.constants")
local util = require("luhtp.util")
local fs = require("lunet.fs")
local logs = require("luhtp.logs")

local CLIENT_DIR = "client"
local INDEX_PATH = "/index.html"

local serve_static = function (req, res, next_mw)
    if req.method ~= "GET" then
        return next_mw()
    end

    local path = req.path or "/"

    if path == "/" then
        path = INDEX_PATH
    end

    local decoded = util.url_decode(path)

    if decoded:find("%.%.", 1, true) or decoded:find("\\", 1, true) then
        logs:write("warning", string.format(
            "[rest/middleware/static.lua] Попытка выхода за пределы клиентской директории. path: %s",
                tostring(path)))
        return res:status(403):send("Forbidden")
    end

    local extension = decoded:match("%.([%w]+)$")

    if not extension then
        return next_mw()
    end

    extension = extension:lower()

    if not constants.MIME_TYPES[extension] then
        return next_mw()
    end

    local file_path = CLIENT_DIR .. decoded
    local stat, err = fs.stat(file_path)

    if not stat then
        if err ~= "no such file or directory" then
            logs:write("info", string.format(
                "[rest/middleware/static.lua] Статический файл не найден. path: %s, error: %s",
                    file_path, tostring(err)))
        end
        return next_mw()
    end

    res:send_file(file_path)
end

return serve_static