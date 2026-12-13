-- game/services/bots/store/insert.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local store_constants = require("services.bots.store.constants")

local insert = function (user_id, model_slug, model_provider, notes, now, thinking, run_every)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/store/insert.lua] Некорректный user_id при создании бота. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end

    if type(model_slug) ~= "string" or model_slug == "" or #model_slug > store_constants.max_model_slug_length then
        logs:write("warning",
            string.format("[services/bots/store/insert.lua] Некорректная модель при создании бота. User_ID: %d, Model: %s",
                user_id, tostring(model_slug)))
        return nil, "bots.model_invalid"
    end

    if model_provider ~= nil and (type(model_provider) ~= "string" or #model_provider > store_constants.max_provider_length) then
        logs:write("warning",
            string.format("[services/bots/store/insert.lua] Некорректный провайдер при создании бота. User_ID: %d, Provider: %s",
                user_id, tostring(model_provider)))
        return nil, "bots.provider_invalid"
    end

    if type(now) ~= "number" or now % 1 ~= 0 or now < 0 then
        logs:write("warning",
            string.format("[services/bots/store/insert.lua] Некорректная метка времени создания бота. User_ID: %d, Now: %s",
                user_id, tostring(now)))
        return nil, "bots.created_at_invalid"
    end

    if type(thinking) ~= "string" or not store_constants.thinking_valid[thinking] then
        logs:write("warning",
            string.format("[services/bots/store/insert.lua] Некорректный режим thinking при создании бота. User_ID: %d, Thinking: %s",
                user_id, tostring(thinking)))
        return nil, "bots.thinking_invalid"
    end

    if type(notes) ~= "string" then
        notes = ""
    end

    if #notes > store_constants.max_notes_length then
        logs:write("warning",
            string.format("[services/bots/store/insert.lua] Слишком длинные заметки при создании бота. User_ID: %d, Длина: %d",
                user_id, #notes))
        return nil, "bots.notes_too_long"
    end

    if run_every == nil then
        run_every = 1
    end

    if type(run_every) ~= "number" or run_every % 1 ~= 0
        or run_every < store_constants.min_run_every or run_every > store_constants.max_run_every then
        logs:write("warning",
            string.format("[services/bots/store/insert.lua] Некорректная частота запуска при создании бота. User_ID: %d, Run_Every: %s",
                user_id, tostring(run_every)))
        return nil, "bots.run_every_invalid"
    end

    local res, err = sqlite:execute([[
        INSERT INTO bots (user_id, enabled, model_slug, model_provider, thinking, run_every, notes, created_at)
        VALUES (?, 1, ?, ?, ?, ?, ?, ?)
    ]], user_id, model_slug, model_provider, thinking, run_every, notes, now)

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/bots/store/insert.lua] Не удалось создать бота. User_ID: %d, Ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "bots.create_failed"
    end

    local bot_id = sqlite.db:last_insert_rowid()

    if type(bot_id) ~= "number" then
        logs:write("error", "[services/bots/store/insert.lua] Не удалось получить id созданного бота")
        return nil, "bots.create_failed"
    end

    logs:write("info",
        string.format("[services/bots/store/insert.lua] Создан новый бот. Bot_ID: %d, User_ID: %d, Model: %s",
            bot_id, user_id, model_slug))

    return bot_id
end

return insert