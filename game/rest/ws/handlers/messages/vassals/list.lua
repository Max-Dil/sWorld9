-- game/rest/ws/handlers/messages/vassals/list.lua
local logs = require("luhtp.logs")
local vassal_list = require("services.vassals.list")

local list = function (result, _, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/vassals/list.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local res, err = vassal_list(user_id)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/vassals/list.lua] Ошибка получения списка вассалов. user_id: %d, код: %s",
                user_id, tostring(err)))
        result.error = err or "vassals.list_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/vassals/list.lua] Список вассалов получен. user_id: %d, вассалов: %d, территорий: %d",
            user_id, #res.vassals, res.total))
end

return list