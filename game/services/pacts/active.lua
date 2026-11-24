-- game/services/pacts/active.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local active = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/pacts/active.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT p.id, p.sender_id, p.target_id, p.days, p.accepted_at, p.pact_expires_at, u.username
        FROM pact_requests p
        LEFT JOIN users u ON u.id = CASE WHEN p.sender_id = ? THEN p.target_id ELSE p.sender_id END
        WHERE (p.sender_id = ? OR p.target_id = ?)
            AND p.status = 'accepted'
            AND p.pact_expires_at IS NOT NULL
            AND p.pact_expires_at > ?
        ORDER BY p.pact_expires_at ASC
        LIMIT ?
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/pacts/active.lua] Не удалось подготовить запрос активных пактов. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "pacts.active_failed"
    end

    local now = os.time()

    stmt:bind_values(user_id, user_id, user_id, now, 200)

    local pacts = {}
    local total = 0

    for row in stmt:nrows() do
        local pact_id = row.id
        local peer_id = row.sender_id == user_id and row.target_id or row.sender_id
        local days = row.days
        local pact_expires_at = row.pact_expires_at

        if type(pact_id) ~= "number" or pact_id % 1 ~= 0 or pact_id < 1
            or type(peer_id) ~= "number" or peer_id % 1 ~= 0 or peer_id < 1
            or type(days) ~= "number" or days % 1 ~= 0 or days < 1
            or type(pact_expires_at) ~= "number" then
            logs:write("warning", string.format(
                "[services/pacts/active.lua] Некорректная строка пакта. user_id: %d, id: %s, peer_id: %s, days: %s",
                    user_id, tostring(pact_id), tostring(peer_id), tostring(days)))
        else
            total = total + 1
            pacts[total] = {
                id = pact_id,
                peer_id = peer_id,
                username = type(row.username) == "string" and row.username or tostring(peer_id),
                days = days,
                accepted_at = type(row.accepted_at) == "number" and row.accepted_at or 0,
                expires_at = pact_expires_at
            }
        end
    end

    logs:write("info", string.format(
        "[services/pacts/active.lua] Список активных пактов получен. user_id: %d, пактов: %d",
            user_id, total))

    return {
        total = total,
        pacts = pacts
    } -- TODO: проверить что реально нужно возрщаать и нужна ли эта таблица
end

return active