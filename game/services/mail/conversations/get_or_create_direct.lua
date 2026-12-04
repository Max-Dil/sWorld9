-- game/services/mail/conversations/get_or_create_direct.lua
local logs = require("luhtp.logs")
local find_direct = require("services.mail.conversations.find_direct")
local create_conversation = require("services.mail.conversations.create_conversation")

local get_or_create_direct = function (user_a, user_b)
    if type(user_a) ~= "number" or user_a % 1 ~= 0 or type(user_b) ~= "number" or user_b % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/mail/conversations/get_or_create_direct.lua] Некорректные id участников диалога. user_a: %s, user_b: %s",
                tostring(user_a), tostring(user_b)))
        return nil, "mail.peer_invalid"
    end

    if user_a == user_b then
        logs:write("warning", string.format(
            "[services/mail/conversations/get_or_create_direct.lua] Попытка создать диалог с самим собой. user_id: %d",
                user_a))
        return nil, "mail.self_send"
    end

    local low = user_a < user_b and user_a or user_b
    local high = user_a < user_b and user_b or user_a

    local conversation_id, err = find_direct(low, high)

    if conversation_id then
        return conversation_id
    end

    if err then
        return nil, err
    end

    conversation_id = create_conversation("direct", { low, high })

    if not conversation_id then
        return nil, "mail.create_failed"
    end

    return conversation_id
end

return get_or_create_direct