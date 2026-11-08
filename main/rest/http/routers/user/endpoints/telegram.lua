-- main/rest/http/routers/user/endpoints/telegram.lua
local user_telegram_update = require("services.user.telegram_update")
local logs = require("luhtp.logs")
local i18n = require("libs.i18n")

local telegram = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local t = i18n.translator(i18n.locale(req))
    local user_id = req.user_id

    if not user_id then
        logs:write("warning", string.format(
            "[main.rest.http.routers.user.endpoints.telegram] Не авторизованный доступ. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized", message = t("common.not_authorized")})
    end

    local body = req:json()

    if not body then
        logs:write("warning", string.format(
            "[main.rest.http.routers.user.endpoints.telegram] Пустое тело запроса. user_id: %d, Host: %s",
                user_id, host))
        return res:status(400):json({code = "common.empty_body", message = t("common.empty_body")})
    end

    if body.telegram == nil and body.tg_chat_id == nil then
        logs:write("warning", string.format(
            "[main.rest.http.routers.user.endpoints.telegram] Не переданы данные. user_id: %d, Host: %s",
                user_id, host))
        return res:status(400):json({code = "user.telegram_required", message = t("user.telegram_required")})
    end

    local tg_chat_id = body.tg_chat_id
    if tg_chat_id ~= nil then
        tg_chat_id = tonumber(tg_chat_id)
        if not tg_chat_id then
            logs:write("warning", string.format(
                "[main.rest.http.routers.user.endpoints.telegram] Не валидный tg_chat_id. user_id: %d, Host: %s",
                    user_id, host))
            return res:status(400):json({code = "user.tg_chat_id_number", message = t("user.tg_chat_id_number")})
        end
    end

    local user, err = user_telegram_update(user_id, body.telegram, tg_chat_id)

    if not user then
        logs:write("error", string.format(
            "[main.rest.http.routers.user.endpoints.telegram] Не удалось обновить telegram. user_id: %d, error: %s, Host: %s",
                user_id, tostring(err), host))
        return res:status(400):json({code = err or "user.telegram_update_failed", message = t(err or "user.telegram_update_failed")})
    end

    return res:status(200):json({user = user})
end

return telegram