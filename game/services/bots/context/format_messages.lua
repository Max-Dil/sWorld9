-- game/services/bots/context/format_messages.lua
local logs = require("luhtp.logs")
local bots_sanitize = require("services.bots.sanitize")

local format_messages = function (messages_list, players)
    if type(messages_list) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/context/format_messages.lua] Список сообщений должен быть таблицей. Тип: %s",
                type(messages_list)))
        return nil, "bots.messages_invalid"
    end

    if type(players) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/context/format_messages.lua] Таблица игроков должна быть таблицей. Тип: %s",
                type(players)))
        return nil, "bots.players_invalid"
    end

    local formatted = {}

    for i = 1, #messages_list do
        local row = messages_list[i]
        local from = "system"

        if type(row.sender_id) == "number" then
            local key = tostring(row.sender_id)
            from = players[key] or ("id_" .. key)
        end

        formatted[i] = {
            from = from,
            text = bots_sanitize(row.body or row.message or "")
        }
    end

    return formatted
end

return format_messages