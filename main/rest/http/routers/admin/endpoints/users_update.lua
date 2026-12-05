-- main/rest/http/routers/admin/endpoints/users_update.lua
local user_set_flags = require("services.user.set_flags")
local user_telegram_update = require("services.user.telegram_update")
local logs = require("luhtp.logs")
local read_json = require("libs.json_body")

local users_update = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local user_id = tonumber(req.params.id)

    if not user_id then
        logs:write("warning",
            string.format("[main/rest/http/routers/admin/endpoints/users_update.lua] Не валидный id пользователя. id: %s, Host: %s",
                tostring(req.params.id), host))
        return res:status(400):json({code = "user.id_invalid"})
    end

    local body = read_json(req)

    if type(body) ~= "table" then
        logs:write("warning",
            string.format("[main/rest/http/routers/admin/endpoints/users_update.lua] Пустое тело запроса. user_id: %d, Host: %s",
                user_id, host))
        return res:status(400):json({code = "common.empty_body"})
    end

    if body.is_admin ~= nil and type(body.is_admin) ~= "boolean" then
        logs:write("warning",
            string.format("[main/rest/http/routers/admin/endpoints/users_update.lua] Не валидный is_admin. user_id: %d, Host: %s",
                user_id, host))
        return res:status(400):json({code = "user.flags_invalid_admin"})
    end

    if body.is_premium ~= nil and type(body.is_premium) ~= "boolean" then
        logs:write("warning",
            string.format("[main/rest/http/routers/admin/endpoints/users_update.lua] Не валидный is_premium. user_id: %d, Host: %s",
                user_id, host))
        return res:status(400):json({code = "user.flags_invalid_premium"})
    end

    if body.premium_months ~= nil then
        local premium_months = tonumber(body.premium_months)

        if not premium_months or premium_months % 1 ~= 0 then
            logs:write("warning",
                string.format("[main/rest/http/routers/admin/endpoints/users_update.lua] Не валидные месяцы премиума. user_id: %d, months: %s, Host: %s",
                    user_id, tostring(body.premium_months), host))
            return res:status(400):json({code = "user.premium_months_invalid"})
        end

        body.premium_months = premium_months
    end

    if body.tg_chat_id ~= nil then
        local tg_chat_id = tonumber(body.tg_chat_id)
        if not tg_chat_id then
            logs:write("warning",
                string.format("[main/rest/http/routers/admin/endpoints/users_update.lua] Не валидный tg_chat_id. user_id: %d, Host: %s",
                    user_id, host))
            return res:status(400):json({code = "user.tg_chat_id_number"})
        end
        body.tg_chat_id = tg_chat_id
    end

    if body.is_admin ~= nil or body.is_premium ~= nil then
        local user, err = user_set_flags(user_id, body.is_admin, body.is_premium, body.premium_months)
        if not user then
            logs:write("error",
                string.format("[main/rest/http/routers/admin/endpoints/users_update.lua] Не удалось обновить флаги. user_id: %d, error: %s, Host: %s",
                    user_id, tostring(err), host))
            return res:status(400):json({code = err or "user.update_failed"})
        end
        if body.telegram == nil and body.tg_chat_id == nil then
            logs:write("info",
                string.format("[main/rest/http/routers/admin/endpoints/users_update.lua] Пользователь обновлён. user_id: %d, Host: %s",
                    user_id, host))
            return res:status(200):json({user = user})
        end
    end

    if body.telegram ~= nil or body.tg_chat_id ~= nil then
        local user, err = user_telegram_update(user_id, body.telegram, body.tg_chat_id)
        if not user then
            logs:write("error",
                string.format("[main/rest/http/routers/admin/endpoints/users_update.lua] Не удалось обновить telegram. user_id: %d, error: %s, Host: %s",
                    user_id, tostring(err), host))
            return res:status(400):json({code = err or "user.telegram_update_failed"})
        end
        logs:write("info",
            string.format("[main/rest/http/routers/admin/endpoints/users_update.lua] Пользователь обновлён. user_id: %d, Host: %s",
                user_id, host))
        return res:status(200):json({user = user})
    end

    logs:write("warning",
        string.format("[main/rest/http/routers/admin/endpoints/users_update.lua] Не переданы поля для обновления. user_id: %d, Host: %s",
            user_id, host))

    return res:status(400):json({code = "user.update_fields_required"})
end

return users_update