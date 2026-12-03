-- game/services/ai/prompt.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local states_prompt = require("states.ai.prompt")
local states_limit = require("states.ai.limit")

local prompt = function (conversation_id, user_id, include_userdata)
    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/prompt.lua] ID диалога должен быть целым числом. Conversation_ID: %s, Тип: %s",
                tostring(conversation_id), type(conversation_id)))
        return nil, "ai.prompt_failed"
    end

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/prompt.lua] ID пользователя должен быть целым числом. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "ai.prompt_failed"
    end

    if include_userdata ~= nil and type(include_userdata) ~= "boolean" then
        logs:write("warning",
            string.format("[services/ai/prompt.lua] Флаг include_userdata должен быть булевым значением. Include_Userdata: %s, Тип: %s",
                tostring(include_userdata), type(include_userdata)))
        return nil, "ai.prompt_failed"
    end

    local stmt, err = sqlite:prepare([[
        SELECT sender_id, body, data
        FROM messages
        WHERE conversation_id = ?
        ORDER BY id DESC
        LIMIT ?;
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/ai/prompt.lua] Не удалось подготовить запрос истории. Conversation_ID: %d, Ошибка: %s",
                conversation_id, tostring(err or sqlite:errmsg())))
        return nil, "ai.prompt_failed"
    end

    local bind_code = stmt:bind_values(conversation_id, 200)

    if bind_code and bind_code ~= sqlite.OK then
        logs:write("error",
            string.format("[services/ai/prompt.lua] Не удалось привязать параметры запроса истории. Conversation_ID: %d, Код: %s, Ошибка: %s",
                conversation_id, tostring(bind_code), tostring(sqlite:errmsg())))
        stmt:reset()
        return nil, "ai.prompt_failed"
    end

    local system = states_prompt.system
    local context_limit = states_limit.context
    local used = #system
    local messages = {}
    local msg_count = 0

    while true do
        local step_code = stmt:step()

        if step_code == sqlite.DONE then
            break
        end

        if step_code ~= sqlite.ROW then
            logs:write("error",
                string.format("[services/ai/prompt.lua] Ошибка чтения истории диалога. Conversation_ID: %d, Код: %s, Ошибка: %s",
                    conversation_id, tostring(step_code), tostring(sqlite:errmsg())))
            stmt:reset()
            return nil, "ai.prompt_failed"
        end

        local sender_id = stmt:get_value(0)
        local body = stmt:get_value(1)
        local data = stmt:get_value(2)

        if type(body) ~= "string" then
            body = ""
        end

        local cost = #body + 8
        local data_block = nil

        if include_userdata and sender_id == user_id and type(data) == "string" and data ~= "" then
            data_block = "Player data (JSON): " .. data
            cost = cost + #data_block + 8
        end

        if msg_count > 0 and used + cost > context_limit then
            break
        end

        used = used + cost

        if data_block then
            msg_count = msg_count + 1
            messages[msg_count] = { role = "user", content = data_block }
        end

        msg_count = msg_count + 1
        if sender_id == user_id then
            messages[msg_count] = { role = "user", content = body }
        else
            messages[msg_count] = { role = "assistant", content = body }
        end
    end

    stmt:reset()

    local left = 1
    local right = msg_count

    while left < right do
        messages[left], messages[right] = messages[right], messages[left]
        left = left + 1
        right = right - 1
    end

    logs:write("info",
        string.format("[services/ai/prompt.lua] Сформирован промпт диалога. Conversation_ID: %d, User_ID: %d, Messages: %d, Bytes: %d",
            conversation_id, user_id, msg_count, used))

    return {
        system = system,
        messages = messages,
        bytes = used
    }
end

return prompt