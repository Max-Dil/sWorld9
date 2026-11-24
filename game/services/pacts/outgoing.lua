-- game/services/pacts/outgoing.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local outgoing = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/pacts/outgoing.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT p.id, p.target_id, p.days, p.status, p.created_at, p.expires_at, u.username
        FROM pact_requests p
        LEFT JOIN users u ON u.id = p.target_id
        WHERE p.sender_id = ? AND p.status IN ('pending', 'declined') AND p.expires_at > ?
        ORDER BY p.created_at DESC
        LIMIT 200
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/pacts/outgoing.lua] Не удалось подготовить запрос исходящих заявок. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "pacts.outgoing_failed"
    end

    stmt:bind_values(user_id, os.time())

    local requests = {}
    local total = 0

    for row in stmt:nrows() do
        local request_id = row.id
        local target_id = row.target_id
        local days = row.days
        local status = row.status

        if type(request_id) ~= "number" or request_id % 1 ~= 0 or request_id < 1
            or type(target_id) ~= "number" or target_id % 1 ~= 0 or target_id < 1
            or type(days) ~= "number" or days % 1 ~= 0 or days < 1
            or (status ~= "pending" and status ~= "declined") then
            logs:write("warning", string.format(
                "[services/pacts/outgoing.lua] Некорректная строка заявки. user_id: %d, id: %s, target_id: %s, days: %s, status: %s",
                    user_id, tostring(request_id), tostring(target_id), tostring(days), tostring(status)))
        else
            total = total + 1
            requests[total] = {
                id = request_id,
                target_id = target_id,
                username = type(row.username) == "string" and row.username or tostring(target_id),
                days = days,
                status = status,
                created_at = type(row.created_at) == "number" and row.created_at or 0,
                expires_at = type(row.expires_at) == "number" and row.expires_at or 0
            }
        end
    end

    logs:write("info", string.format(
        "[services/pacts/outgoing.lua] Список исходящих заявок получен. user_id: %d, заявок: %d",
            user_id, total))

    return {
        total = total,
        requests = requests
    } -- TODO: проверить что реально нужно возрщаать и нужна ли эта таблица
end

return outgoing