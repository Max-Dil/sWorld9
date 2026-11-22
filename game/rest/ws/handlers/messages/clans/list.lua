-- game/rest/ws/handlers/messages/clans/list.lua
local logs = require("luhtp.logs")
local clans_list = require("services.clans.list")

local list = function (result, data, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/list.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local query = data.query

    if query ~= nil and type(query) ~= "string" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/list.lua] Некорректный поисковый запрос. user_id: %d, query: %s",
                user_id, tostring(query)))
        result.error = "clans.query_invalid"
        return
    end

    local res, err = clans_list(query)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/clans/list.lua] Ошибка получения списка кланов. user_id: %d, код: %s",
                user_id, tostring(err)))
        result.error = err or "clans.list_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/clans/list.lua] Список кланов получен. user_id: %d, кланов: %d",
            user_id, res.total))
end

return list