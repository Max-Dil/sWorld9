-- main/rest/http/routers/user/endpoints/telegram.lua
local user_telegram_update = require("services.user.telegram_update")
local logs = require("luhtp.logs")

local telegram = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local user_id = req.user_id

    if not user_id then
        logs:write("warning", string.format(
            "[main.rest.http.routers.user.endpoints.telegram] Не авторизованный доступ. Host: %s",
                host))
        return res:status(401):json({message = "Не авторизован"})
    end

    local body = req:json()

    if not body then
        logs:write("warning", string.format(
            "[main.rest.http.routers.user.endpoints.telegram] Пустое тело запроса. user_id: %d, Host: %s",
                user_id, host))
        return res:status(400):json({message = "Пустое тело запроса"})
    end

    if body.telegram == nil and body.tg_chat_id == nil then
        logs:write("warning", string.format(
            "[main.rest.http.routers.user.endpoints.telegram] Не переданы данные. user_id: %d, Host: %s",
                user_id, host))
        return res:status(400):json({message = "Необходимо указать telegram или tg_chat_id"})
    end

    local tg_chat_id = body.tg_chat_id
    if tg_chat_id ~= nil then
        tg_chat_id = tonumber(tg_chat_id)
        if not tg_chat_id then
            logs:write("warning", string.format(
                "[main.rest.http.routers.user.endpoints.telegram] Не валидный tg_chat_id. user_id: %d, Host: %s",
                    user_id, host))
            return res:status(400):json({message = "tg_chat_id должен быть числом"})
        end
    end

    local user, err = user_telegram_update(user_id, body.telegram, tg_chat_id)

    if not user then
        logs:write("error", string.format(
            "[main.rest.http.routers.user.endpoints.telegram] Не удалось обновить telegram. user_id: %d, error: %s, Host: %s",
                user_id, tostring(err), host))
        return res:status(400):json({message = err or "Не удалось обновить telegram"})
    end

    return res:status(200):json({user = user})
end

return telegram