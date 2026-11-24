-- game/services/pacts/decline.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local user_set_key = require("services.user.set_key")

local decline = function (user_id, request_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/pacts/decline.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    if type(request_id) ~= "number" or request_id % 1 ~= 0 or request_id < 1 then
        logs:write("warning", string.format(
            "[services/pacts/decline.lua] Некорректный id заявки. user_id: %d, request_id: %s",
                user_id, tostring(request_id)))
        return nil, "pacts.request_invalid"
    end

    local sender_id, tx_error
    local tx_callback = function ()
        local stmt = sqlite:prepare([[
            SELECT sender_id, target_id, status
            FROM pact_requests
            WHERE id = ?
        ]])

        if not stmt then
            tx_error = "pacts.decline_failed"
            logs:write("error", string.format(
                "[services/pacts/decline.lua] Не удалось подготовить запрос заявки. user_id: %d, ошибка: %s",
                    user_id, tostring(sqlite:errmsg())))
            error(tx_error)
        end

        stmt:bind_values(request_id)

        if stmt:step() ~= sqlite.ROW then
            tx_error = "pacts.request_not_found"
            logs:write("warning", string.format(
                "[services/pacts/decline.lua] Заявка не найдена. user_id: %d, request_id: %d",
                    user_id, request_id))
            error(tx_error)
        end

        sender_id = stmt:get_value(0)
        local target_id = stmt:get_value(1)
        local status = stmt:get_value(2)

        if type(sender_id) ~= "number" or sender_id % 1 ~= 0 or sender_id < 1
            or target_id ~= user_id then
            if target_id ~= user_id then
                tx_error = "pacts.not_target"
            else
                tx_error = "pacts.decline_failed"
            end

            logs:write("warning", string.format(
                "[services/pacts/decline.lua] Некорректные данные заявки. user_id: %d, request_id: %d, sender_id: %s, target_id: %s",
                    user_id, request_id, tostring(sender_id), tostring(target_id)))
            error(tx_error)
        end

        if status == "declined" then
            tx_error = "pacts.request_declined"
            logs:write("warning", string.format(
                "[services/pacts/decline.lua] Заявка уже отклонена. user_id: %d, request_id: %d",
                    user_id, request_id))
            error(tx_error)
        end

        if status == "accepted" then
            tx_error = "pacts.already_accepted"
            logs:write("warning", string.format(
                "[services/pacts/decline.lua] Заявка уже принята. user_id: %d, request_id: %d",
                    user_id, request_id))
            error(tx_error)
        end

        local res = sqlite:execute([[
            UPDATE pact_requests
            SET status = 'declined'
            WHERE id = ? AND status = 'pending'
        ]], request_id)

        if res ~= sqlite.DONE or sqlite:changes() ~= 1 then
            tx_error = "pacts.decline_failed"
            logs:write("error", string.format(
                "[services/pacts/decline.lua] Не удалось отклонить заявку. user_id: %d, request_id: %d, код: %s, ошибка: %s",
                    user_id, request_id, tostring(res), tostring(sqlite:errmsg())))
            error(tx_error)
        end

        local ok_refund, refund_err = user_set_key(sender_id,
            "energy = CASE WHEN energy + ? > ? THEN ? ELSE energy + ? END",
            { 1, 72, 72, 1 })

        if not ok_refund then
            tx_error = refund_err or "pacts.decline_failed"
            logs:write("error", string.format(
                "[services/pacts/decline.lua] Не удалось вернуть энергию. sender_id: %d, request_id: %d, код: %s",
                    sender_id, request_id, tostring(refund_err)))
            error(tx_error)
        end
    end

    local ok, tx_err = transaction("services/pacts/decline.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/pacts/decline.lua] Отклонение не выполнено. user_id: %d, request_id: %s, ошибка: %s",
                user_id, tostring(request_id), tostring(tx_error or tx_err)))
        return nil, tx_error or "pacts.decline_failed"
    end

    logs:write("info", string.format(
        "[services/pacts/decline.lua] Заявка отклонена. user_id: %d, sender_id: %d, request_id: %d",
            user_id, sender_id, request_id))

    return {
        id = request_id,
        sender_id = sender_id
    } -- TODO: проверить что реально нужно возрщаать и нужна ли эта таблица
end

return decline