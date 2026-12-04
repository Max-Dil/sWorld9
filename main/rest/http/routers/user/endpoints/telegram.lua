-- main/rest/http/routers/user/endpoints/telegram.lua
local user_telegram_update = require("services.user.telegram_update")
local logs = require("luhtp.logs")
local read_json = require("libs.json_body")

local telegram = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local user_id = req.user_id

    if not user_id then
        logs:write("warning",
            string.format("[main/rest/http/routers/user/endpoints/telegram.lua] Не авторизованный доступ. Host: %s",
                host))
        return res:status(401):json({code = "common.not_authorized"})
    end

    local body = read_json(req)

    if type(body) ~= "table" then
        logs:write("warning",
            string.format("[main/rest/http/routers/user/endpoints/telegram.lua] Пустое тело запроса. user_id: %d, Host: %s",
                user_id, host))
        return res:status(400):json({code = "common.empty_body"})
    end

    if body.telegram == nil and body.tg_chat_id == nil then
        logs:write("warning",
            string.format("[main/rest/http/routers/user/endpoints/telegram.lua] Не переданы данные. user_id: %d, Host: %s",
                user_id, host))
        return res:status(400):json({code = "user.telegram_required"})
    end

    local tg_chat_id = body.tg_chat_id
    if tg_chat_id ~= nil then
        tg_chat_id = tonumber(tg_chat_id)
        if not tg_chat_id then
            logs:write("warning",
                string.format("[main/rest/http/routers/user/endpoints/telegram.lua] Не валидный tg_chat_id. user_id: %d, Host: %s",
                    user_id, host))
            return res:status(400):json({code = "user.tg_chat_id_number"})
        end
    end

    local user, err = user_telegram_update(user_id, body.telegram, tg_chat_id)

    if not user then
        logs:write("error",
            string.format("[main/rest/http/routers/user/endpoints/telegram.lua] Не удалось обновить telegram. user_id: %d, error: %s, Host: %s",
                user_id, tostring(err), host))
        return res:status(400):json({code = err or "user.telegram_update_failed"})
    end

    logs:write("info",
        string.format("[main/rest/http/routers/user/endpoints/telegram.lua] Telegram обновлён. user_id: %d, Host: %s",
            user_id, host))

    return res:status(200):json({user = user})
end

return telegram