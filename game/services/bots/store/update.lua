-- game/services/bots/store/update.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local store_constants = require("services.bots.store.constants")

local update = function (bot_id, fields)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id < 1 then
        logs:write("warning",
            string.format("[services/bots/store/update.lua] Некорректный id бота. Bot_ID: %s, Тип: %s",
                tostring(bot_id), type(bot_id)))
        return nil, "bots.id_invalid"
    end

    if type(fields) ~= "table" or next(fields) == nil then
        logs:write("warning",
            string.format("[services/bots/store/update.lua] Не переданы поля для обновления бота. Bot_ID: %d, Тип: %s",
                bot_id, type(fields)))
        return nil, "bots.nothing_to_update"
    end

    local sets = {}
    local values = {}

    if fields.enabled ~= nil then
        if type(fields.enabled) ~= "number" or fields.enabled % 1 ~= 0 or (fields.enabled ~= 0 and fields.enabled ~= 1) then
            logs:write("warning",
                string.format("[services/bots/store/update.lua] Некорректное значение enabled. Bot_ID: %d, Enabled: %s",
                    bot_id, tostring(fields.enabled)))
            return nil, "bots.enabled_invalid"
        end
        sets[#sets + 1] = "enabled = ?"
        values[#values + 1] = fields.enabled
    end

    if fields.model_slug ~= nil then
        if type(fields.model_slug) ~= "string" or fields.model_slug == "" or #fields.model_slug > store_constants.max_model_slug_length then
            logs:write("warning",
                string.format("[services/bots/store/update.lua] Некорректная модель при обновлении бота. Bot_ID: %d, Model: %s",
                    bot_id, tostring(fields.model_slug)))
            return nil, "bots.model_invalid"
        end
        sets[#sets + 1] = "model_slug = ?"
        values[#values + 1] = fields.model_slug
    end

    if fields.model_provider ~= nil then
        if type(fields.model_provider) ~= "string" or #fields.model_provider > store_constants.max_provider_length then
            logs:write("warning",
                string.format("[services/bots/store/update.lua] Некорректный провайдер при обновлении бота. Bot_ID: %d, Provider: %s",
                    bot_id, tostring(fields.model_provider)))
            return nil, "bots.provider_invalid"
        end

        if fields.model_provider == "" then
            sets[#sets + 1] = "model_provider = NULL"
        else
            sets[#sets + 1] = "model_provider = ?"
            values[#values + 1] = fields.model_provider
        end
    end

    if fields.thinking ~= nil then
        if type(fields.thinking) ~= "string" or not store_constants.thinking_valid[fields.thinking] then
            logs:write("warning",
                string.format("[services/bots/store/update.lua] Некорректный режим thinking при обновлении бота. Bot_ID: %d, Thinking: %s",
                    bot_id, tostring(fields.thinking)))
            return nil, "bots.thinking_invalid"
        end
        sets[#sets + 1] = "thinking = ?"
        values[#values + 1] = fields.thinking
    end

    if fields.run_every ~= nil then
        if type(fields.run_every) ~= "number" or fields.run_every % 1 ~= 0
            or fields.run_every < store_constants.min_run_every
            or fields.run_every > store_constants.max_run_every then
            logs:write("warning",
                string.format("[services/bots/store/update.lua] Некорректная частота запуска при обновлении бота. Bot_ID: %d, Run_Every: %s",
                    bot_id, tostring(fields.run_every)))
            return nil, "bots.run_every_invalid"
        end
        sets[#sets + 1] = "run_every = ?"
        values[#values + 1] = fields.run_every
    end

    if fields.notes ~= nil then
        if type(fields.notes) ~= "string" or #fields.notes > store_constants.max_notes_length then
            logs:write("warning",
                string.format("[services/bots/store/update.lua] Некорректные заметки при обновлении бота. Bot_ID: %d, Тип: %s",
                    bot_id, type(fields.notes)))
            return nil, "bots.notes_too_long"
        end
        sets[#sets + 1] = "notes = ?"
        values[#values + 1] = fields.notes
    end

    if fields.modules ~= nil then
        if type(fields.modules) ~= "string" or #fields.modules > store_constants.max_modules_length then
            logs:write("warning",
                string.format("[services/bots/store/update.lua] Некорректные модули при обновлении бота. Bot_ID: %d, Тип: %s",
                    bot_id, type(fields.modules)))
            return nil, "bots.modules_invalid"
        end
        sets[#sets + 1] = "modules = ?"
        values[#values + 1] = fields.modules
    end

    if #sets == 0 then
        logs:write("warning",
            string.format("[services/bots/store/update.lua] Нет допустимых полей для обновления бота. Bot_ID: %d",
                bot_id))
        return nil, "bots.nothing_to_update"
    end

    local sql = "UPDATE bots SET " .. table.concat(sets, ", ") .. " WHERE id = ?"
    values[#values + 1] = bot_id

    local res, err = sqlite:execute(sql, table.unpack(values, 1, #values))

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/bots/store/update.lua] Не удалось обновить бота. Bot_ID: %d, Ошибка: %s",
                bot_id, tostring(err or sqlite:errmsg())))
        return nil, "bots.update_failed"
    end

    if sqlite:changes() == 0 then
        logs:write("warning",
            string.format("[services/bots/store/update.lua] Бот для обновления не найден. Bot_ID: %d",
                bot_id))
        return nil, "bots.not_found"
    end

    logs:write("info",
        string.format("[services/bots/store/update.lua] Обновлены настройки бота. Bot_ID: %d, Полей: %d",
            bot_id, #sets))

    return true
end

return update