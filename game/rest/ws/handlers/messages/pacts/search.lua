-- game/rest/ws/handlers/messages/pacts/search.lua
local logs = require("luhtp.logs")
local pacts_search = require("services.pacts.search")

local search = function (result, data, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/pacts/search.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local name = data.name

    if type(name) ~= "string" or name:match("^%s*(.-)%s*$") == "" then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/pacts/search.lua] Некорректное имя для поиска. user_id: %d, тип: %s",
                user_id, type(name)))
        result.error = "pacts.name_invalid"
        return
    end

    local res, err = pacts_search(user_id, name)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/pacts/search.lua] Ошибка поиска игроков. user_id: %d, код: %s",
                user_id, tostring(err)))
        result.error = err or "pacts.search_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/pacts/search.lua] Поиск игроков выполнен. user_id: %d, найдено: %d",
            user_id, #res))
end

return search