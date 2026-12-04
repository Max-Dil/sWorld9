-- game/rest/ws/handlers/messages/mail/price.lua
local logs = require("luhtp.logs")
local mail_price = require("services.mail.price")
local mail_resolve = require("services.mail.resolve")

local price = function (result, data, ws)
    local user_id = ws.user_id
    local recipient = data.recipient

    if recipient == nil or (type(recipient) ~= "number" and type(recipient) ~= "string") then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/price.lua] Некорректный получатель. user_id: %d, тип: %s",
                user_id, type(recipient)))
        result.error = "mail.recipient_invalid"
        return
    end

    local target_user_id, target_name, resolve_err = mail_resolve(user_id, recipient)

    if not target_user_id then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/price.lua] Получатель не найден. user_id: %d, код: %s",
                user_id, tostring(resolve_err)))
        result.error = resolve_err or "mail.recipient_not_found"
        return
    end

    local cost, price_err = mail_price(user_id, target_user_id)

    if not cost then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/mail/price.lua] Не удалось рассчитать цену. user_id: %d, код: %s",
                user_id, tostring(price_err)))
        result.error = price_err or "mail.price_failed"
        return
    end

    result.data = cost

    logs:write("info",
        string.format("[rest/ws/handlers/messages/mail/price.lua] Цена сообщения рассчитана. user_id: %d, cost: %s",
            user_id, tostring(cost)))
end

return price