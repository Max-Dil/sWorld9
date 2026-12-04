-- game/rest/ws/handlers/messages/clans/join.lua
local logs = require("luhtp.logs")
local clans_join = require("services.clans.join")

local join = function (result, data, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/join.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local clan_id = data.clan_id

    if type(clan_id) ~= "number" or clan_id % 1 ~= 0 or clan_id < 1 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/clans/join.lua] Некорректный id клана. user_id: %d, clan_id: %s",
                user_id, tostring(clan_id)))
        result.error = "clans.clan_invalid"
        return
    end

    local res, err = clans_join(user_id, clan_id)

    if not res then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/clans/join.lua] Вступление не выполнено. user_id: %d, clan_id: %s, код: %s",
                user_id, tostring(data.clan_id), tostring(err)))
        result.error = err or "clans.join_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/clans/join.lua] Игрок вступил в клан. user_id: %d, clan_id: %d",
            user_id, res))
end

return join