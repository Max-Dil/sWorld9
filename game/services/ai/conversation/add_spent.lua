-- game/services/ai/conversation/add_spent.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local add_spent = function (conversation_id, amount)
    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0
        or type(amount) ~= "number" or amount < 0 or amount % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/conversation/add_spent.lua] Некорректные параметры трат. conversation_id: %s, amount: %s",
                tostring(conversation_id), tostring(amount)))
        return nil, "ai.conversation_invalid"
    end

    if amount == 0 then
        return true
    end

    local res, err = sqlite:execute(
        "UPDATE ai_conversations SET spent = spent + ? WHERE conversation_id = ?",
        amount, conversation_id)

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/ai/conversation/add_spent.lua] Не удалось учесть траты. conversation_id: %d, ошибка: %s",
                conversation_id, tostring(err or sqlite:errmsg())))
        return nil, "ai.conversation_invalid"
    end

    logs:write("info",
        string.format("[services/ai/conversation/add_spent.lua] Учтены траты ИИ-диалога. conversation_id: %d, amount: %d",
            conversation_id, amount))

    return true
end

return add_spent