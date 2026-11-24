-- game/rest/middleware/static.lua
local constants = require("luhtp.constants")
local util = require("luhtp.util")
local fs = require("lunet.fs")
local logs = require("luhtp.logs")
local config = require("libs.config")

local CLIENT_DIR = "client"
local RELEASE_DIR = CLIENT_DIR .. "/release"
local RELEASE_CLIENT = config.get_bool("RELEASE_CLIENT") == true

if RELEASE_CLIENT then
    logs:write("info", "[rest/middleware/static.lua] RELEASE_CLIENT включён — статика раздаётся из client/release")
else
    logs:write("info", "[rest/middleware/static.lua] RELEASE_CLIENT выключен — статика раздаётся из client")
end

local dirs = table.new(2, 0)
local serve_static = function (req, res, next_mw)
    if req.method ~= "GET" then
        return next_mw()
    end

    local path = req.path or "/"

    if path == "/" then
        path = "/index.html"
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

    table.clear(dirs)

    if RELEASE_CLIENT then
        dirs[#dirs+1] = RELEASE_DIR
    end

    dirs[#dirs+1] = CLIENT_DIR

    local file_path = nil
    local err = nil

    for index, dir in ipairs(dirs) do
        local candidate = dir .. decoded
        local stat, stat_err = fs.stat(candidate)

        if stat then
            if index > 1 then
                logs:write("warning", string.format(
                    "[rest/middleware/static.lua] Файл отсутствует в client/release, отдан из client. path: %s",
                        decoded))
            end
            file_path = candidate
            break
        end

        err = stat_err
    end

    if not file_path then
        if err ~= "no such file or directory" then
            logs:write("info", string.format(
                "[rest/middleware/static.lua] Статический файл не найден. path: %s, error: %s",
                    decoded, tostring(err)))
        end
        return next_mw()
    end

    res:send_file(file_path)
end

return serve_static