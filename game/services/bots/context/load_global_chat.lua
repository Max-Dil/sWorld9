-- game/services/bots/context/load_global_chat.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local load_global_chat = function (seen_id)
    if seen_id == nil then
        return {
            messages = {},
            newest_id = nil
        }
    end

    if type(seen_id) ~= "number" or seen_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/context/load_global_chat.lua] Некорректный seen_id. Seen_ID: %s, Тип: %s",
                tostring(seen_id), type(seen_id)))
        return nil, "bots.seen_id_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT c.id, c.sender_id, c.message
        FROM chat_messages c
        WHERE c.id > ? AND c.type = 'user'
        ORDER BY c.id DESC
        LIMIT 5
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/bots/context/load_global_chat.lua] Не удалось подготовить запрос глобального чата. Ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(seen_id)

    local messages_list = {}

    for row in stmt:nrows() do
        messages_list[#messages_list + 1] = row
    end

    local count = #messages_list

    for i = 1, math.floor(count / 2) do
        local j = count + 1 - i
        messages_list[i], messages_list[j] = messages_list[j], messages_list[i]
    end

    return {
        messages = messages_list,
        newest_id = count > 0 and messages_list[count].id or nil
    }
end

return load_global_chat