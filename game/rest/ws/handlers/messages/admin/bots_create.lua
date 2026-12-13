-- game/rest/ws/handlers/messages/admin/bots_create.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local admin_check = require("services.user.admin.check")
local bots_config = require("services.bots.config")
local bots_store_count = require("services.bots.store.count")
local bots_store_constants = require("services.bots.store.constants")
local bots_store_alloc_user_id = require("services.bots.store.alloc_user_id")
local bots_store_insert = require("services.bots.store.insert")
local user_create = require("services.user.create")
local transaction = require("services.transaction")
local spawn_spawn = require("services.grid.spawn.spawn")
local ai_config_get = require("services.ai.config.get")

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

local name_taken = function (name)
    local stmt, err = sqlite:prepare(
        "SELECT id FROM users WHERE username = ? COLLATE NOCASE LIMIT 1")

    if not stmt then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/admin/bots_create.lua] Не удалось подготовить запрос ника. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(name)
    local res = stmt:step()

    if res == sqlite.ROW then
        return true
    elseif res == sqlite.DONE then
        return false
    else
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/admin/bots_create.lua] Ошибка проверки ника. код: %s, ошибка: %s",
                tostring(res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end
end

local provider_valid = function (provider)
    if type(provider) ~= "string" or provider == "" then
        return true
    end

    return ai_config_get(provider) ~= nil
end

local thinking_valid = { [""] = true, low = true, medium = true, high = true }

local cleanup_failed_bot = function (user_id, bot_id)
    if type(bot_id) == "number" then
        sqlite:execute("DELETE FROM bots WHERE id = ?", bot_id)
    end

    if type(user_id) == "number" then
        sqlite:execute("DELETE FROM bot_logs WHERE bot_id IN (SELECT id FROM bots WHERE user_id = ?)", user_id)
        sqlite:execute("DELETE FROM bots WHERE user_id = ?", user_id)
        sqlite:execute("DELETE FROM users WHERE id = ?", user_id)
    end
end

local create = function (result, data, ws)
    local ok, err = admin_check(ws)

    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_create.lua] Доступ запрещён. user_id: %s",
                tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    local name = validate_name(data.name)

    if not name then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_create.lua] Некорректное имя бота. admin_id: %d, тип: %s",
                admin_id, type(data.name)))
        result.error = "bots.name_invalid"
        return
    end

    if type(data.model_slug) ~= "string" or data.model_slug == "" or #data.model_slug > 128 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_create.lua] Некорректная модель бота. admin_id: %d, тип: %s",
                admin_id, type(data.model_slug)))
        result.error = "bots.model_invalid"
        return
    end

    if not provider_valid(data.model_provider) then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_create.lua] Некорректный провайдер модели. admin_id: %d, провайдер: %s",
                admin_id, tostring(data.model_provider)))
        result.error = "bots.provider_invalid"
        return
    end

    local thinking = type(data.thinking) == "string" and data.thinking or ""

    if not thinking_valid[thinking] then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_create.lua] Некорректный режим мышления. admin_id: %d, thinking: %s",
                admin_id, tostring(data.thinking)))
        result.error = "bots.thinking_invalid"
        return
    end

    if type(data.notes) ~= "string" or #data.notes > 4000 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_create.lua] Некорректные заметки бота. admin_id: %d, тип: %s, размер: %s",
                admin_id, type(data.notes), tostring(type(data.notes) == "string" and #data.notes or nil)))
        result.error = "bots.notes_too_long"
        return
    end

    local run_every = data.run_every == nil and bots_store_constants.min_run_every or data.run_every

    if type(run_every) ~= "number" or run_every % 1 ~= 0
        or run_every < bots_store_constants.min_run_every
        or run_every > bots_store_constants.max_run_every then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_create.lua] Некорректная частота запуска бота. admin_id: %d, run_every: %s",
                admin_id, tostring(run_every)))
        result.error = "bots.run_every_invalid"
        return
    end

    if bots_store_count() >= bots_config.max_bots() then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_create.lua] Достигнут лимит ботов. admin_id: %d",
                admin_id))
        result.error = "bots.limit_reached"
        return
    end

    local taken, taken_err = name_taken(name)

    if taken == nil then
        result.error = taken_err
        return
    end

    if taken then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_create.lua] Имя бота уже занято. admin_id: %d, имя: %s",
                admin_id, name))
        result.error = "bots.name_taken"
        return
    end

    local user_id
    local bot_id
    local tx_error

    local tx_callback = function ()
        local alloc_id, alloc_err = bots_store_alloc_user_id()

        if not alloc_id then
            tx_error = alloc_err
            error(tx_error)
        end

        user_id = alloc_id

        local created, create_err = user_create(user_id)

        if not created then
            tx_error = create_err or "bots.create_failed"
            error(tx_error)
        end

        local updated = sqlite:execute(
            "UPDATE users SET username = ?, is_bot = 1 WHERE id = ?",
            name, user_id)

        if updated ~= sqlite.DONE then
            tx_error = "bots.create_failed"
            error(tx_error)
        end

        local inserted, insert_err = bots_store_insert(
            user_id, data.model_slug, data.model_provider, data.notes, os.time(), thinking, run_every)

        if not inserted then
            tx_error = insert_err or "bots.create_failed"
            error(tx_error)
        end

        bot_id = inserted
    end

    local ok_tx, tx_err = transaction("rest/ws/handlers/messages/admin/bots_create.lua", tx_callback)

    if not ok_tx then
        cleanup_failed_bot(user_id, bot_id)
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/admin/bots_create.lua] Создание бота не выполнено. admin_id: %d, ошибка: %s",
                admin_id, tostring(tx_error or tx_err)))
        result.error = tx_error or "bots.create_failed"
        return
    end

    local spawned, released, spawn_err = spawn_spawn(user_id, "en")

    if not spawned then
        cleanup_failed_bot(user_id, bot_id)
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/admin/bots_create.lua] Спавн бота не выполнен. admin_id: %d, user_id: %d, ошибка: %s",
                admin_id, user_id, tostring(released or spawn_err)))
        result.error = released or spawn_err or "bots.spawn_failed"
        return
    end

    result.data = { id = bot_id, user_id = user_id }

    logs:write("admin", string.format(
        "[rest/ws/handlers/messages/admin/bots_create.lua] Администратор user_id: %d создал бота. bot_id: %d, user_id: %d, имя: %s, модель: %s (%s), мышление: %s, запуск каждые: %d тиков",
            admin_id, bot_id, user_id, name,
            tostring(data.model_slug), tostring(data.model_provider), thinking, run_every))
end

return create