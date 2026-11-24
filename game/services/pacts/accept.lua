-- game/services/pacts/accept.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local user_pay = require("services.user.pay")
local user_get_key = require("services.user.get_key")
local pact_notify = require("services.mail.pact_notify")
local insert = require("services.mail.insert")
local quest_progress = require("services.quests.progress")

local accept = function (user_id, request_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/pacts/accept.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    if type(request_id) ~= "number" or request_id % 1 ~= 0 or request_id < 1 then
        logs:write("warning", string.format(
            "[services/pacts/accept.lua] Некорректный id заявки. user_id: %d, request_id: %s",
                user_id, tostring(request_id)))
        return nil, "pacts.request_invalid"
    end

    local sender_id, days, pact_expires_at, tx_error
    local pushes = {}
    local tx_callback = function ()
        local stmt = sqlite:prepare([[
            SELECT sender_id, target_id, days, status, expires_at
            FROM pact_requests
            WHERE id = ?
        ]])

        if not stmt then
            tx_error = "pacts.accept_failed"
            logs:write("error", string.format(
                "[services/pacts/accept.lua] Не удалось подготовить запрос заявки. user_id: %d, ошибка: %s",
                    user_id, tostring(sqlite:errmsg())))
            error(tx_error)
        end

        stmt:bind_values(request_id)

        if stmt:step() ~= sqlite.ROW then
            tx_error = "pacts.request_not_found"
            logs:write("warning", string.format(
                "[services/pacts/accept.lua] Заявка не найдена. user_id: %d, request_id: %d",
                    user_id, request_id))
            error(tx_error)
        end

        sender_id = stmt:get_value(0)
        local target_id = stmt:get_value(1)
        days = stmt:get_value(2)
        local status = stmt:get_value(3)
        local expires_at = stmt:get_value(4)

        if target_id ~= user_id then
            tx_error = "pacts.not_target"
            logs:write("warning", string.format(
                "[services/pacts/accept.lua] Заявка адресована другому игроку. user_id: %d, request_id: %d, target_id: %s",
                    user_id, request_id, tostring(target_id)))
            error(tx_error)
        end

        if type(sender_id) ~= "number" or sender_id % 1 ~= 0 or sender_id < 1
            or type(days) ~= "number" or days % 1 ~= 0 or days < 1
            or type(expires_at) ~= "number" then
            tx_error = "pacts.accept_failed"
            logs:write("error", string.format(
                "[services/pacts/accept.lua] Некорректные данные заявки. user_id: %d, request_id: %d, sender_id: %s, days: %s",
                    user_id, request_id, tostring(sender_id), tostring(days)))
            error(tx_error)
        end

        if status == "declined" then
            tx_error = "pacts.request_declined"
            logs:write("warning", string.format(
                "[services/pacts/accept.lua] Заявка уже отклонена. user_id: %d, request_id: %d",
                    user_id, request_id))
            error(tx_error)
        end

        if status == "accepted" then
            tx_error = "pacts.already_accepted"
            logs:write("warning", string.format(
                "[services/pacts/accept.lua] Заявка уже принята. user_id: %d, request_id: %d",
                    user_id, request_id))
            error(tx_error)
        end

        if expires_at <= os.time() then
            tx_error = "pacts.request_expired"
            logs:write("warning", string.format(
                "[services/pacts/accept.lua] Заявка истекла. user_id: %d, request_id: %d",
                    user_id, request_id))
            error(tx_error)
        end

        local paid, pay_err = user_pay(user_id, nil, 1)

        if not paid then
            tx_error = pay_err or "pacts.accept_failed"
            error(tx_error)
        end

        local accepted_at = os.time()
        pact_expires_at = accepted_at + days * 86400

        local res = sqlite:execute([[
            UPDATE pact_requests
            SET status = 'accepted', accepted_at = ?, pact_expires_at = ?
            WHERE id = ? AND status = 'pending'
        ]], accepted_at, pact_expires_at, request_id)

        if res ~= sqlite.DONE or sqlite:changes() ~= 1 then
            tx_error = "pacts.accept_failed"
            logs:write("error", string.format(
                "[services/pacts/accept.lua] Не удалось принять заявку. user_id: %d, request_id: %d, код: %s, ошибка: %s",
                    user_id, request_id, tostring(res), tostring(sqlite:errmsg())))
            error(tx_error)
        end

        local acceptor_name = user_get_key(user_id, "username")

        if not acceptor_name or type(acceptor_name) ~= "string" then
            acceptor_name = tostring(user_id)
        end

        local data
        local enc_ok, encoded = pcall(cjson.encode, {
            type = "accepted",
            days = days,
            expires_at = pact_expires_at
        })

        if enc_ok then
            data = encoded
        end

        local mail_res, mail_err = pact_notify(user_id, sender_id, acceptor_name, data)

        if not mail_res then
            tx_error = mail_err or "mail.send_failed"
            logs:write("error", string.format(
                "[services/pacts/accept.lua] Не удалось отправить письмо о принятии. user_id: %d, sender_id: %d, код: %s",
                    user_id, sender_id, tostring(mail_err)))
            error(tx_error)
        end

        pushes[#pushes + 1] = mail_res
    end

    local ok, tx_err = transaction("services/pacts/accept.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/pacts/accept.lua] Принятие не выполнено. user_id: %d, request_id: %s, ошибка: %s",
                user_id, tostring(request_id), tostring(tx_error or tx_err)))
        return nil, tx_error or "pacts.accept_failed"
    end

    for i = 1, #pushes do
        insert.push_mail_new(pushes[i].user_id, pushes[i].payload)
    end

    logs:write("info", string.format(
        "[services/pacts/accept.lua] Пакт заключён. user_id: %d, sender_id: %d, request_id: %d, days: %d, до: %d",
            user_id, sender_id, request_id, days, pact_expires_at))

    local day_key

    if days == 1 then
        day_key = "pact_1"
    elseif days == 3 then
        day_key = "pact_3"
    elseif days == 7 then
        day_key = "pact_7"
    end

    if day_key then
        quest_progress.add(user_id, day_key, 1)
        quest_progress.add(sender_id, day_key, 1)
    end

    quest_progress.add(user_id, "pact_any", 1)
    quest_progress.add(sender_id, "pact_any", 1)

    return {
        id = request_id,
        sender_id = sender_id,
        days = days,
        expires_at = pact_expires_at
    } -- TODO: проверить что реально нужно возрщаать и нужна ли эта таблица
end

return accept