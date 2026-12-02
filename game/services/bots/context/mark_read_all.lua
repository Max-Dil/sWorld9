-- game/services/bots/context/mark_read_all.lua
local logs = require("luhtp.logs")
local bots_context_mark_read = require("services.bots.context.mark_read")

local mark_read_all = function (user_id, conversation_ids)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/context/mark_read_all.lua] Некорректный id игрока. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "bots.user_id_invalid"
    end

    if type(conversation_ids) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/context/mark_read_all.lua] Список диалогов должен быть таблицей. User_ID: %d, Тип: %s",
                user_id, type(conversation_ids)))
        return nil, "bots.conversation_ids_invalid"
    end

    local marked_count = 0

    for i = 1, #conversation_ids do
        local conversation_id = conversation_ids[i]

        if type(conversation_id) == "number" and conversation_id % 1 == 0 then
            local ok, err = bots_context_mark_read(conversation_id, user_id)

            if ok then
                marked_count = marked_count + 1
            else
                logs:write("error",
                    string.format("[services/bots/context/mark_read_all.lua] Ошибка отметки диалога прочитанным. User_ID: %d, Conversation_ID: %d, Ошибка: %s",
                        user_id, conversation_id, tostring(err)))
            end
        end
    end

    if marked_count > 0 then
        logs:write("info",
            string.format("[services/bots/context/mark_read_all.lua] Диалоги отмечены прочитанными. User_ID: %d, Количество: %d",
                user_id, marked_count))
    end

    return true
end

return mark_read_all