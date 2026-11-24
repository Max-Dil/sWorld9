-- game/rest/ws/handlers/messages/quests/pixel.lua
local logs = require("luhtp.logs")
local progress = require("services.quests.progress")

local pixel = function (result, _, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/quests/pixel.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    progress.add(user_id, "pixel_graphics", 1)

    result.data = true

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/quests/pixel.lua] Включена пиксельная графика. user_id: %d",
            user_id))
end

return pixel