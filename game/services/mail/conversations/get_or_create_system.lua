-- game/services/mail/conversations/get_or_create_system.lua
local logs = require("luhtp.logs")
local find_system = require("services.mail.conversations.find_system")
local create_conversation = require("services.mail.conversations.create_conversation")

local get_or_create_system = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/mail/conversations/get_or_create_system.lua] Некорректный id игрока для системного диалога. user_id: %s",
                tostring(user_id)))
        return nil, "mail.peer_invalid"
    end

    local conversation_id, err = find_system(user_id)

    if conversation_id then
        return conversation_id
    end

    if err then
        return nil, err
    end

    conversation_id = create_conversation("system", { user_id })

    if not conversation_id then
        return nil, "mail.create_failed"
    end

    return conversation_id
end

return get_or_create_system