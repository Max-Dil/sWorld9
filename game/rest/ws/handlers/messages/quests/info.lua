-- game/rest/ws/handlers/messages/quests/info.lua
local logs = require("luhtp.logs")
local quests_info = require("services.quests.info")

local info = function (result, _, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/quests/info.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local res, err = quests_info(user_id)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/quests/info.lua] Не удалось получить квесты. user_id: %d, код: %s",
                user_id, tostring(err)))
        result.error = err or "quests.info_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/quests/info.lua] Квесты отправлены. user_id: %d, квестов: %d, ежедневных: %d",
            user_id, #res.quests, #res.daily))
end

return info