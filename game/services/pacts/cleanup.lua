-- game/services/pacts/cleanup.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local user_set_key = require("services.user.set_key")
local pact_notify = require("services.mail.pact_notify")
local insert = require("services.mail.insert")

local process = function ()
    local now = os.time()
    local expired = 0
    local ended = 0
    local pushes = {}
    local tx_error

    local tx_callback = function ()
        local stmt = sqlite:prepare([[
            SELECT id, sender_id
            FROM pact_requests
            WHERE status = 'pending' AND expires_at <= ?
        ]])

        if not stmt then
            tx_error = "pacts.cleanup_failed"
            logs:write("error", string.format(
                "[services/pacts/cleanup.lua] Не удалось подготовить запрос истёкших заявок. ошибка: %s",
                    tostring(sqlite:errmsg())))
            error(tx_error)
        end

        stmt:bind_values(now)

        local rows = {}

        for row in stmt:nrows() do
            rows[#rows + 1] = row
        end

        for i = 1, #rows do
            local row = rows[i]

            if type(row.id) ~= "number" or type(row.sender_id) ~= "number" then
                logs:write("warning", string.format(
                    "[services/pacts/cleanup.lua] Некорректная строка истёкшей заявки. id: %s, sender_id: %s",
                        tostring(row.id), tostring(row.sender_id)))
            else
                local ok_refund, refund_err = user_set_key(row.sender_id,
                    "energy = CASE WHEN energy + ? > ? THEN ? ELSE energy + ? END",
                    { 1, 72, 72, 1 })

                if not ok_refund then
                    tx_error = refund_err or "pacts.cleanup_failed"
                    logs:write("error", string.format(
                        "[services/pacts/cleanup.lua] Не удалось вернуть энергию. request_id: %d, sender_id: %d, код: %s",
                            row.id, row.sender_id, tostring(refund_err)))
                    error(tx_error)
                end
            end
        end

        expired = #rows

        local res = sqlite:execute([[
            DELETE FROM pact_requests
            WHERE status IN ('pending', 'declined') AND expires_at <= ?
        ]], now)

        if res ~= sqlite.DONE then
            tx_error = "pacts.cleanup_failed"
            logs:write("error", string.format(
                "[services/pacts/cleanup.lua] Не удалось удалить истёкшие заявки. код: %s, ошибка: %s",
                    tostring(res), tostring(sqlite:errmsg())))
            error(tx_error)
        end

        stmt = sqlite:prepare([[
            SELECT p.id, p.sender_id, p.target_id, p.days, p.pact_expires_at,
                   s.username AS sender_name,
                   t.username AS target_name
            FROM pact_requests p
            LEFT JOIN users s ON s.id = p.sender_id
            LEFT JOIN users t ON t.id = p.target_id
            WHERE p.status = 'accepted' AND p.pact_expires_at <= ?
        ]])

        if not stmt then
            tx_error = "pacts.cleanup_failed"
            logs:write("error", string.format(
                "[services/pacts/cleanup.lua] Не удалось подготовить запрос закончившихся пактов. ошибка: %s",
                    tostring(sqlite:errmsg())))
            error(tx_error)
        end

        stmt:bind_values(now)

        rows = {}

        for row in stmt:nrows() do
            rows[#rows + 1] = row
        end

        for i = 1, #rows do
            local row = rows[i]

            if type(row.id) ~= "number" or type(row.sender_id) ~= "number" or type(row.target_id) ~= "number"
                or type(row.days) ~= "number" or type(row.pact_expires_at) ~= "number" then
                logs:write("warning", string.format(
                    "[services/pacts/cleanup.lua] Некорректная строка закончившегося пакта. id: %s, sender_id: %s, target_id: %s",
                        tostring(row.id), tostring(row.sender_id), tostring(row.target_id)))
            else
                local data
                local enc_ok, encoded = pcall(cjson.encode, {
                    type = "ended",
                    days = row.days,
                    expires_at = row.pact_expires_at
                })

                if enc_ok then
                    data = encoded
                end

                local sender_name = type(row.sender_name) == "string" and row.sender_name or tostring(row.sender_id)
                local target_name = type(row.target_name) == "string" and row.target_name or tostring(row.target_id)

                local mail_to_sender, mail_err = pact_notify(row.target_id, row.sender_id, target_name, data)

                if not mail_to_sender then
                    tx_error = mail_err or "pacts.cleanup_failed"
                    logs:write("error", string.format(
                        "[services/pacts/cleanup.lua] Не удалось отправить письмо об окончании пакта. request_id: %d, sender_id: %d, код: %s",
                            row.id, row.sender_id, tostring(mail_err)))
                    error(tx_error)
                end

                local mail_to_target, target_mail_err = pact_notify(row.sender_id, row.target_id, sender_name, data)

                if not mail_to_target then
                    tx_error = target_mail_err or "pacts.cleanup_failed"
                    logs:write("error", string.format(
                        "[services/pacts/cleanup.lua] Не удалось отправить письмо об окончании пакта. request_id: %d, target_id: %d, код: %s",
                            row.id, row.target_id, tostring(target_mail_err)))
                    error(tx_error)
                end

                pushes[#pushes + 1] = mail_to_sender
                pushes[#pushes + 1] = mail_to_target
            end
        end

        ended = #rows

        res = sqlite:execute([[
            DELETE FROM pact_requests
            WHERE status = 'accepted' AND pact_expires_at <= ?
        ]], now)

        if res ~= sqlite.DONE then
            tx_error = "pacts.cleanup_failed"
            logs:write("error", string.format(
                "[services/pacts/cleanup.lua] Не удалось удалить закончившиеся пакты. код: %s, ошибка: %s",
                    tostring(res), tostring(sqlite:errmsg())))
            error(tx_error)
        end
    end

    local ok, tx_err = transaction("services/pacts/cleanup.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/pacts/cleanup.lua] Очистка пактов не выполнена. ошибка: %s",
                tostring(tx_error or tx_err)))
        return nil, tx_error or "pacts.cleanup_failed"
    end

    for i = 1, #pushes do
        insert.push_mail_new(pushes[i].user_id, pushes[i].payload)
    end

    if expired > 0 or ended > 0 then
        logs:write("info", string.format(
            "[services/pacts/cleanup.lua] Очистка пактов выполнена. истёкших заявок: %d, закончившихся пактов: %d",
                expired, ended))
    end

    return {
        expired = expired,
        ended = ended
    } -- TODO: проверить что реально нужно возрщаать и нужна ли эта таблица
end

return process