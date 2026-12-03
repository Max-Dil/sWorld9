-- game/services/ai/conversation/get_row.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local get_row = function (user_id, conversation_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/conversation/get_row.lua] Некорректные id. user_id: %s, conversation_id: %s",
                tostring(user_id), tostring(conversation_id)))
        return nil, "ai.conversation_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT ac.conversation_id, ac.user_id, ac.model_id, ac.include_userdata, ac.spent
        FROM ai_conversations ac
        JOIN conversation_members cm ON cm.conversation_id = ac.conversation_id AND cm.user_id = ac.user_id
        WHERE ac.conversation_id = ? AND ac.user_id = ?
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/ai/conversation/get_row.lua] Не удалось подготовить запрос ИИ-диалога. conversation_id: %d, ошибка: %s",
                conversation_id, tostring(err or sqlite:errmsg())))
        return nil, "ai.conversation_invalid"
    end

    stmt:bind_values(conversation_id, user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return {
            conversation_id = stmt:get_value(0),
            user_id = stmt:get_value(1),
            model_id = stmt:get_value(2),
            include_userdata = stmt:get_value(3),
            spent = stmt:get_value(4)
        }
    elseif res == sqlite.DONE then
        return nil, "ai.conversation_invalid"
    else
        logs:write("error",
            string.format("[services/ai/conversation/get_row.lua] Ошибка чтения ИИ-диалога. conversation_id: %d, код: %s, ошибка: %s",
                conversation_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "ai.conversation_invalid"
    end
end

return get_row