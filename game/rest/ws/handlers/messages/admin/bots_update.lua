-- game/rest/ws/handlers/messages/admin/bots_update.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local admin_check = require("services.user.admin.check")
local bots_store = require("services.bots.store")
local ai_config = require("services.ai.config")
local bots_modules = require("services.bots.modules.init")

local provider_valid = function (provider)
    if type(provider) ~= "string" or provider == "" then
        return true
    end

    return ai_config.get(provider) ~= nil
end

local thinking_valid = { [""] = true, low = true, medium = true, high = true }

local BOT_SUFFIX = ".bot"

local validate_name = function (name)
    if type(name) ~= "string" then
        return nil
    end

    local trimmed = name:match("^%s*(.-)%s*$")

    if #trimmed < 2 or #trimmed > 24 then
        return nil
    end

    for i = 1, #trimmed do
        local byte = trimmed:byte(i)

        if byte < 32 then
            return nil
        end
    end

    if trimmed:lower():sub(-4) == BOT_SUFFIX then
        return trimmed
    end

    if #trimmed > 20 then
        return nil
    end

    return trimmed .. BOT_SUFFIX
end

local name_taken = function (name, exclude_user_id)
    local stmt, err = sqlite:prepare([[
        SELECT id FROM users
        WHERE username = ? COLLATE NOCASE AND id != ?
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/admin/bots_update.lua] Не удалось подготовить запрос ника. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(name, exclude_user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return true
    elseif res == sqlite.DONE then
        return false
    else
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/admin/bots_update.lua] Ошибка проверки ника. код: %s, ошибка: %s",
                tostring(res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end
end

local update = function (result, data, ws)
    local ok, err = admin_check(ws)

    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_update.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    if type(data.id) ~= "number" or data.id % 1 ~= 0 or data.id < 1 then
        result.error = "bots.id_invalid"
        return
    end

    local bot, bot_err = bots_store.get(data.id)

    if not bot then
        result.error = bot_err
        return
    end

    local fields = {}

    if data.enabled ~= nil then
        if type(data.enabled) ~= "boolean" then
            result.error = "bots.enabled_invalid"
            return
        end
        fields.enabled = data.enabled and 1 or 0
    end

    if data.model_slug ~= nil then
        fields.model_slug = data.model_slug
    end

    if data.model_provider ~= nil then
        fields.model_provider = data.model_provider
    end

    if data.thinking ~= nil then
        if type(data.thinking) ~= "string" or not thinking_valid[data.thinking] then
            result.error = "bots.thinking_invalid"
            return
        end
        fields.thinking = data.thinking
    end

    if data.notes ~= nil then
        fields.notes = data.notes
    end

    if data.modules ~= nil then
        if type(data.modules) ~= "table" then
            logs:write("warning", string.format(
                "[rest/ws/handlers/messages/admin/bots_update.lua] Некорректное состояние модулей. admin_id: %d, bot_id: %d",
                    admin_id, data.id))
            result.error = "bots.modules_invalid"
            return
        end

        fields.modules = bots_modules.encode(data.modules)
    end

    if data.model_provider ~= nil and not provider_valid(fields.model_provider) then
        result.error = "bots.provider_invalid"
        return
    end

    if fields.model_slug ~= nil
        and (type(fields.model_slug) ~= "string" or fields.model_slug == "" or #fields.model_slug > 128) then
        result.error = "bots.model_invalid"
        return
    end

    if fields.notes ~= nil and (type(fields.notes) ~= "string" or #fields.notes > 4000) then
        result.error = "bots.notes_too_long"
        return
    end

    local new_name = nil

    if data.name ~= nil then
        new_name = validate_name(data.name)

        if not new_name then
            result.error = "bots.name_invalid"
            return
        end

        if new_name ~= bot.username then
            local taken, taken_err = name_taken(new_name, bot.user_id)

            if taken == nil then
                result.error = taken_err
                return
            end

            if taken then
                result.error = "bots.name_taken"
                return
            end
        else
            new_name = nil
        end
    end

    local updated, update_err = bots_store.update(data.id, fields)

    if not updated then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_update.lua] Обновление бота не выполнено. admin_id: %d, bot_id: %d, ошибка: %s",
                admin_id, data.id, tostring(update_err)))
        result.error = update_err
        return
    end

    if new_name then
        local res = sqlite:execute(
            "UPDATE users SET username = ? WHERE id = ?", new_name, bot.user_id)

        if res ~= sqlite.DONE then
            logs:write("error", string.format(
                "[rest/ws/handlers/messages/admin/bots_update.lua] Не удалось обновить имя бота. admin_id: %d, user_id: %d",
                    admin_id, bot.user_id))
        end
    end

    result.data = { id = data.id }

    logs:write("admin", string.format(
        "[admin/bots_update] Администратор user_id: %d обновил бота. bot_id: %d, поля: %s",
            admin_id, data.id,
            table.concat({
                fields.enabled ~= nil and "enabled" or nil,
                fields.model_slug ~= nil and "model_slug" or nil,
                fields.model_provider ~= nil and "model_provider" or nil,
                fields.thinking ~= nil and ("thinking=" .. fields.thinking) or nil,
                fields.notes ~= nil and "notes" or nil,
                fields.modules ~= nil and "modules" or nil,
                new_name and "username" or nil
            }, ", ")))
end

return update