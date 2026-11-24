-- game/services/pacts/create.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local user_pay = require("services.user.pay")
local user_get_key = require("services.user.get_key")
local pact_notify = require("services.mail.pact_notify")
local insert = require("services.mail.insert")
local quest_progress = require("services.quests.progress")

local DAYS = { [1] = true, [3] = true, [7] = true }

local create = function (user_id, target_id, days)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/pacts/create.lua] Некорректный id отправителя. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    if type(target_id) ~= "number" or target_id % 1 ~= 0 or target_id < 1 then
        logs:write("warning", string.format(
            "[services/pacts/create.lua] Некорректный id получателя. user_id: %d, target_id: %s",
                user_id, tostring(target_id)))
        return nil, "pacts.target_invalid"
    end

    if target_id == user_id then
        logs:write("warning", string.format(
            "[services/pacts/create.lua] Попытка отправить заявку самому себе. user_id: %d",
                user_id))
        return nil, "pacts.self"
    end

    if not DAYS[days] then
        logs:write("warning", string.format(
            "[services/pacts/create.lua] Некорректный срок пакта. user_id: %d, target_id: %d, days: %s",
                user_id, target_id, tostring(days)))
        return nil, "pacts.days_invalid"
    end

    local request_id, tx_error
    local pushes = {}
    local tx_callback = function ()
        local stmt = sqlite:prepare([[
            SELECT username
            FROM users
            WHERE id = ?
        ]])

        if not stmt then
            tx_error = "pacts.create_failed"
            logs:write("error", string.format(
                "[services/pacts/create.lua] Не удалось подготовить запрос получателя. user_id: %d, ошибка: %s",
                    user_id, tostring(sqlite:errmsg())))
            error(tx_error)
        end

        stmt:bind_values(target_id)

        if stmt:step() ~= sqlite.ROW then
            tx_error = "pacts.target_not_found"
            logs:write("warning", string.format(
                "[services/pacts/create.lua] Игрок не найден. user_id: %d, target_id: %d",
                    user_id, target_id))
            error(tx_error)
        end

        local target_name = stmt:get_value(0)

        if type(target_name) ~= "string" or target_name == "" then
            target_name = tostring(target_id)
        end

        stmt = sqlite:prepare([[
            SELECT id, status
            FROM pact_requests
            WHERE ((sender_id = ? AND target_id = ?) OR (sender_id = ? AND target_id = ?))
                AND (
                    (status IN ('pending', 'declined') AND expires_at > ?)
                    OR (status = 'accepted' AND pact_expires_at > ?)
                )
            LIMIT 1
        ]])

        if not stmt then
            tx_error = "pacts.create_failed"
            logs:write("error", string.format(
                "[services/pacts/create.lua] Не удалось подготовить запрос существующих заявок. user_id: %d, ошибка: %s",
                    user_id, tostring(sqlite:errmsg())))
            error(tx_error)
        end

        local now = os.time()

        stmt:bind_values(user_id, target_id, target_id, user_id, now, now)

        if stmt:step() == sqlite.ROW then
            local status = stmt:get_value(1)

            if status == "accepted" then
                tx_error = "pacts.pact_active"
            else
                tx_error = "pacts.request_exists"
            end

            logs:write("warning", string.format(
                "[services/pacts/create.lua] Заявка между игроками уже существует. user_id: %d, target_id: %d, статус: %s",
                    user_id, target_id, tostring(status)))
            error(tx_error)
        end

        local sender_name = user_get_key(user_id, "username")

        if not sender_name or type(sender_name) ~= "string" then
            sender_name = tostring(user_id)
        end

        local paid, pay_err = user_pay(user_id, nil, 1)

        if not paid then
            tx_error = pay_err or "pacts.create_failed"
            error(tx_error)
        end

        local res = sqlite:execute([[
            INSERT INTO pact_requests (sender_id, target_id, days, status, created_at, expires_at)
            VALUES (?, ?, ?, 'pending', ?, ?)
        ]], user_id, target_id, days, now, now + 86400)

        if res ~= sqlite.DONE then
            tx_error = "pacts.create_failed"
            logs:write("error", string.format(
                "[services/pacts/create.lua] Не удалось создать заявку. user_id: %d, target_id: %d, код: %s, ошибка: %s",
                    user_id, target_id, tostring(res), tostring(sqlite:errmsg())))
            error(tx_error)
        end

        request_id = sqlite.db:last_insert_rowid()

        if type(request_id) ~= "number" then
            tx_error = "pacts.create_failed"
            logs:write("error", string.format(
                "[services/pacts/create.lua] Не удалось получить id заявки. user_id: %d, target_id: %d",
                    user_id, target_id))
            error(tx_error)
        end

        local data
        local enc_ok, encoded = pcall(cjson.encode, {
            type = "request",
            days = days,
            request_id = request_id
        })

        if enc_ok then
            data = encoded
        end

        local mail_res, mail_err = pact_notify(user_id, target_id, sender_name, data)

        if not mail_res then
            tx_error = mail_err or "mail.send_failed"
            logs:write("error", string.format(
                "[services/pacts/create.lua] Не удалось отправить письмо о заявке. user_id: %d, target_id: %d, код: %s",
                    user_id, target_id, tostring(mail_err)))
            error(tx_error)
        end

        pushes[#pushes + 1] = mail_res
    end

    local ok, tx_err = transaction("services/pacts/create.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/pacts/create.lua] Заявка не создана. user_id: %d, target_id: %s, days: %s, ошибка: %s",
                user_id, tostring(target_id), tostring(days), tostring(tx_error or tx_err)))
        return nil, tx_error or "pacts.create_failed"
    end

    for i = 1, #pushes do
        insert.push_mail_new(pushes[i].user_id, pushes[i].payload)
    end

    logs:write("info", string.format(
        "[services/pacts/create.lua] Заявка на пакт отправлена. user_id: %d, target_id: %d, days: %d, request_id: %d",
            user_id, target_id, days, request_id))

    quest_progress.add(user_id, "pact_any", 1)

    return {
        id = request_id,
        target_id = target_id,
        days = days,
        expires_at = os.time() + 86400
    } -- TODO: проверить что реально нужно возрщаать и нужна ли эта таблица
end

return create