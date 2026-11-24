-- game/rest/ws/handlers/messages/quests/claim.lua
local logs = require("luhtp.logs")
local quests_claim = require("services.quests.claim")

local claim = function (result, data, ws)
    local user_id = ws.user_id
    local quest_id = data.quest_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/quests/claim.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    if type(quest_id) ~= "number" or quest_id % 1 ~= 0 or quest_id < 1 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/quests/claim.lua] Некорректный id квеста. user_id: %d, quest_id: %s, тип: %s",
                user_id, tostring(quest_id), type(quest_id)))
        result.error = "quests.id_invalid"
        return
    end

    local res, err = quests_claim(user_id, quest_id)

    if not res then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/quests/claim.lua] Награда не получена. user_id: %d, quest_id: %d, код: %s",
                user_id, quest_id, tostring(err)))
        result.error = err or "quests.claim_failed"
        return
    end

    result.data = res

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/quests/claim.lua] Награда получена. user_id: %d, quest_id: %d, quest_key: %s",
            user_id, quest_id, res.quest_key))
end

return claim