-- game/rest/ws/handlers/messages/admin/bots_update.lua
local logs = require("luhtp.logs")
local user_admin_check = require("services.user.admin.check")
local bots_store_get = require("services.bots.store.get")
local bots_store_update = require("services.bots.store.update")
local bots_store_constants = require("services.bots.store.constants")
local bots_modules_init = require("services.bots.modules.init")
local ai_config_get = require("services.ai.config.get")
local bots_name_validate = require("services.bots.name_validate")
local bots_name_check = require("services.bots.name_check")
local user_set_key = require("services.user.set_key")

local update = function(result, data, ws)
    local ok, err = user_admin_check(ws)

    if not ok then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/admin/bots_update.lua] Доступ запрещён. user_id: %s",
                tostring(ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    if type(data) ~= "table" then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/admin/bots_update.lua] Некорректный формат данных. admin_id: %d, type: %s",
                admin_id, type(data)))
        result.error = "common.data_invalid"
        return
    end

    if type(data.id) ~= "number" or data.id % 1 ~= 0 or data.id < 1 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/admin/bots_update.lua] Некорректный id бота. admin_id: %d, bot_id: %s",
                admin_id, tostring(data.id)))
        result.error = "bots.id_invalid"
        return
    end

    local bot, bot_err = bots_store_get(data.id)

    if not bot then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/admin/bots_update.lua] Не удалось получить бота. admin_id: %d, bot_id: %d, ошибка: %s",
                admin_id, data.id, tostring(bot_err)))
        result.error = bot_err or "bots.not_found"
        return
    end

    local fields = nil

    if data.enabled ~= nil then
        if type(data.enabled) ~= "boolean" then
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/admin/bots_update.lua] Некорректное значение enabled. admin_id: %d, bot_id: %d, type: %s",
                    admin_id, data.id, type(data.enabled)))
            result.error = "bots.enabled_invalid"
            return
        end
        fields = fields or {}
        fields.enabled = data.enabled and 1 or 0
    end

    if data.model_provider ~= nil then
        if type(data.model_provider) ~= "string" or data.model_provider == "" or ai_config_get(data.model_provider) == nil then
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/admin/bots_update.lua] Некорректный провайдер модели. admin_id: %d, bot_id: %d, provider: %s",
                    admin_id, data.id, tostring(data.model_provider)))
            result.error = "bots.provider_invalid"
            return
        end
        fields = fields or {}
        fields.model_provider = data.model_provider
    end

    if data.model_slug ~= nil then
        if type(data.model_slug) ~= "string" or data.model_slug == "" or #data.model_slug > 128 then
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/admin/bots_update.lua] Некорректный model_slug. admin_id: %d, bot_id: %d, type: %s",
                    admin_id, data.id, type(data.model_slug)))
            result.error = "bots.model_invalid"
            return
        end
        fields = fields or {}
        fields.model_slug = data.model_slug
    end

    if data.thinking ~= nil then
        if type(data.thinking) ~= "string"
            or (data.thinking ~= "" and data.thinking ~= "low" and data.thinking ~= "medium" and data.thinking ~= "high") then
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/admin/bots_update.lua] Некорректное значение thinking. admin_id: %d, bot_id: %d, thinking: %s",
                    admin_id, data.id, tostring(data.thinking)))
            result.error = "bots.thinking_invalid"
            return
        end
        fields = fields or {}
        fields.thinking = data.thinking
    end

    if data.run_every ~= nil then
        if type(data.run_every) ~= "number" or data.run_every % 1 ~= 0
            or data.run_every < bots_store_constants.min_run_every
            or data.run_every > bots_store_constants.max_run_every then
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/admin/bots_update.lua] Некорректная частота запуска. admin_id: %d, bot_id: %d, run_every: %s",
                    admin_id, data.id, tostring(data.run_every)))
            result.error = "bots.run_every_invalid"
            return
        end
        fields = fields or {}
        fields.run_every = data.run_every
    end

    if data.notes ~= nil then
        if type(data.notes) ~= "string" or #data.notes > 4000 then
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/admin/bots_update.lua] Некорректное поле notes. admin_id: %d, bot_id: %d, type: %s",
                    admin_id, data.id, type(data.notes)))
            result.error = "bots.notes_too_long"
            return
        end
        fields = fields or {}
        fields.notes = data.notes
    end

    if data.modules ~= nil then
        if type(data.modules) ~= "table" then
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/admin/bots_update.lua] Некорректное состояние модулей. admin_id: %d, bot_id: %d, type: %s",
                    admin_id, data.id, type(data.modules)))
            result.error = "bots.modules_invalid"
            return
        end

        local encoded_modules, encode_err = bots_modules_init.encode(data.modules)

        if not encoded_modules then
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/admin/bots_update.lua] Ошибка кодирования модулей бота. admin_id: %d, bot_id: %d, ошибка: %s",
                    admin_id, data.id, tostring(encode_err)))
            result.error = encode_err or "bots.modules_invalid"
            return
        end

        fields = fields or {}
        fields.modules = encoded_modules
    end

    local new_name = nil

    if data.name ~= nil then
        if type(data.name) ~= "string" then
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/admin/bots_update.lua] Некорректный тип имени бота. admin_id: %d, bot_id: %d, type: %s",
                    admin_id, data.id, type(data.name)))
            result.error = "bots.name_invalid"
            return
        end

        local validated_name, name_err = bots_name_validate(data.name)

        if not validated_name then
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/admin/bots_update.lua] Некорректное имя бота. admin_id: %d, bot_id: %d, ошибка: %s",
                    admin_id, data.id, tostring(name_err)))
            result.error = name_err or "bots.name_invalid"
            return
        end

        if validated_name ~= bot.username then
            local taken, taken_err = bots_name_check(validated_name, bot.user_id)

            if taken == nil then
                logs:write("error",
                    string.format("[rest/ws/handlers/messages/admin/bots_update.lua] Ошибка проверки имени бота. admin_id: %d, bot_id: %d, ошибка: %s",
                        admin_id, data.id, tostring(taken_err)))
                result.error = taken_err or "bots.name_check_failed"
                return
            end

            if taken then
                logs:write("warning",
                    string.format("[rest/ws/handlers/messages/admin/bots_update.lua] Имя бота уже занято. admin_id: %d, bot_id: %d, name: %s",
                        admin_id, data.id, validated_name))
                result.error = "bots.name_taken"
                return
            end

            new_name = validated_name
        end
    end

    if not fields and not new_name then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/admin/bots_update.lua] Нет полей для обновления бота. admin_id: %d, bot_id: %d",
                admin_id, data.id))
        result.error = "bots.nothing_to_update"
        return
    end

    if fields then
        local updated, update_err = bots_store_update(data.id, fields)

        if not updated then
            logs:write("error",
                string.format("[rest/ws/handlers/messages/admin/bots_update.lua] Обновление бота не выполнено. admin_id: %d, bot_id: %d, ошибка: %s",
                    admin_id, data.id, tostring(update_err)))
            result.error = update_err or "bots.update_failed"
            return
        end
    end

    if new_name then
        local name_updated, set_err = user_set_key(bot.user_id, "username = ?", new_name)

        if not name_updated then
            logs:write("error",
                string.format("[rest/ws/handlers/messages/admin/bots_update.lua] Обновление имени бота не выполнено. admin_id: %d, user_id: %d, ошибка: %s",
                    admin_id, bot.user_id, tostring(set_err)))
            result.error = set_err or "bots.name_update_failed"
            return
        end
    end

    logs:write("admin",
        string.format("[rest/ws/handlers/messages/admin/bots_update.lua] Администратор обновил бота. admin_id: %d, bot_id: %d",
            admin_id, data.id))
end

return update