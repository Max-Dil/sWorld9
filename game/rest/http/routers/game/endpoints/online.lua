-- game/rest/http/routers/game/endpoints/online.lua
local logs = require("luhtp.logs")
local admin_online = require("services.user.admin.online")

local online = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"

    local count = admin_online.count_users()

    logs:write("info",
        string.format("[game/rest/http/routers/game/endpoints/online.lua] Запрос количества активных игроков. online: %d, Host: %s",
            count, host))

    return res:status(200):json({ online = count })
end

return online