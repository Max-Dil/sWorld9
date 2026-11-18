-- game/services/chat/get_history.lua
local logs = require("luhtp.logs")
local config = require("libs.config")
local sqlite = require("db.sqlite.sqlite")
local constants = require("services.chat.constants")

local get_retention = function ()
    local retention = config.get_number("CHAT_RETENTION_HOURS") or constants.DEFAULT_RETENTION

    if type(retention) ~= "number" or retention < 1 or retention > constants.MAX_RETENTION then
        retention = constants.DEFAULT_RETENTION
    end

    return retention
end

local get_history = function (limit)
    if limit == nil then
        limit = constants.DEFAULT_LIMIT
    end

    if type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1 or limit > constants.MAX_LIMIT then
        logs:write("warning", string.format(
            "[services/chat/get_history.lua] Некорректный лимит. limit: %s, тип: %s",
                tostring(limit), type(limit)))
        return nil, "chat.limit_invalid"
    end

    local since = os.time() - get_retention() * 3600

    local stmt, err = sqlite:prepare([[
        SELECT c.id, c.sender_id, COALESCE(u.username, '') AS sender_name,
               COALESCE(u.color, ?) AS sender_color,
               c.message, c.type, c.created_at
        FROM chat_messages c
        LEFT JOIN users u ON u.id = c.sender_id
        WHERE c.created_at > ?
        ORDER BY c.id DESC
        LIMIT ?
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/chat/get_history.lua] Не удалось подготовить запрос истории. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "chat.history_failed"
    end

    stmt:bind_values(constants.DEFAULT_COLOR, since, limit)

    local msgs = {}
    local n_msgs = 0

    for row in stmt:nrows() do
        n_msgs = n_msgs + 1
        msgs[n_msgs] = row
    end

    for i = 1, math.floor(n_msgs / 2) do
        local j = n_msgs + 1 - i
        msgs[i], msgs[j] = msgs[j], msgs[i]
    end

    return msgs
end

return get_history