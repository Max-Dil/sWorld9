-- game/services/pacts/incoming.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local incoming = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/pacts/incoming.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT p.id, p.sender_id, p.days, p.created_at, p.expires_at, u.username
        FROM pact_requests p
        LEFT JOIN users u ON u.id = p.sender_id
        WHERE p.target_id = ? AND p.status = 'pending' AND p.expires_at > ?
        ORDER BY p.created_at DESC
        LIMIT ?
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/pacts/incoming.lua] Не удалось подготовить запрос входящих заявок. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "pacts.incoming_failed"
    end

    stmt:bind_values(user_id, os.time(), 200)

    local requests = {}
    local total = 0

    for row in stmt:nrows() do
        local request_id = row.id
        local sender_id = row.sender_id
        local days = row.days

        if type(request_id) ~= "number" or request_id % 1 ~= 0 or request_id < 1
            or type(sender_id) ~= "number" or sender_id % 1 ~= 0 or sender_id < 1
            or type(days) ~= "number" or days % 1 ~= 0 or days < 1 then
            logs:write("warning", string.format(
                "[services/pacts/incoming.lua] Некорректная строка заявки. user_id: %d, id: %s, sender_id: %s, days: %s",
                    user_id, tostring(request_id), tostring(sender_id), tostring(days)))
        else
            total = total + 1
            requests[total] = {
                id = request_id,
                sender_id = sender_id,
                username = type(row.username) == "string" and row.username or tostring(sender_id),
                days = days,
                created_at = type(row.created_at) == "number" and row.created_at or 0,
                expires_at = type(row.expires_at) == "number" and row.expires_at or 0
            }
        end
    end

    logs:write("info", string.format(
        "[services/pacts/incoming.lua] Список входящих заявок получен. user_id: %d, заявок: %d",
            user_id, total))

    return {
        total = total,
        requests = requests
    } -- TODO: проверить что реально нужно возрщаать и нужна ли эта таблица
end

return incoming