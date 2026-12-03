-- game/services/ai/conversation.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local states_provider = require("states.ai.provider")
local states_premium = require("states.ai.premium")
local ai_config_get = require("services.ai.config.get")
local user_get_key = require("services.user.get_key")

local get_row = function (user_id, conversation_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/ai/conversation.lua] Некорректные id. user_id: %s, conversation_id: %s",
                tostring(user_id), tostring(conversation_id)))
        return nil, "ai.conversation_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT ac.conversation_id, ac.user_id, ac.model_id, ac.include_userdata, ac.spent
        FROM ai_conversations ac
        JOIN conversation_members cm ON cm.conversation_id = ac.conversation_id AND cm.user_id = ac.user_id
        WHERE ac.conversation_id = ? AND ac.user_id = ?
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/ai/conversation.lua] Не удалось подготовить запрос ИИ-диалога. conversation_id: %d, ошибка: %s",
                conversation_id, tostring(err or sqlite:errmsg())))
        return nil, "ai.conversation_invalid"
    end

    stmt:bind_values(conversation_id, user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return {
            conversation_id = stmt:get_value(0),
            user_id = stmt:get_value(1),
            model_id = stmt:get_value(2),
            include_userdata = stmt:get_value(3),
            spent = stmt:get_value(4)
        }
    elseif res == sqlite.DONE then
        return nil, "ai.conversation_invalid"
    else
        logs:write("error", string.format(
            "[services/ai/conversation.lua] Ошибка чтения ИИ-диалога. conversation_id: %d, код: %s, ошибка: %s",
                conversation_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "ai.conversation_invalid"
    end
end

local check_model = function (user_id, model_id)
    if type(model_id) ~= "number" or model_id % 1 ~= 0 or not states_provider[model_id] then
        logs:write("warning", string.format(
            "[services/ai/conversation.lua] Неизвестная модель. user_id: %s, model_id: %s",
                tostring(user_id), tostring(model_id)))
        return nil, "ai.model_invalid"
    end

    local provider = ai_config_get(states_provider[model_id].provider)

    if not provider then
        logs:write("warning", string.format(
            "[services/ai/conversation.lua] Провайдер модели не настроен в .env. model_id: %s, провайдер: %s",
                tostring(model_id), tostring(states_provider[model_id].provider)))
        return nil, "ai.provider_missing"
    end

    if states_premium[model_id] then
        local is_premium = user_get_key(user_id, "is_premium")

        if is_premium ~= 1 and is_premium ~= true then
            logs:write("warning", string.format(
                "[services/ai/conversation.lua] Модель доступна только с премиумом. user_id: %d, model_id: %d",
                    user_id, model_id))
            return nil, "ai.premium_required"
        end
    end

    return true
end

local create = function (user_id, model_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/ai/conversation.lua] Некорректный id игрока. user_id: %s", tostring(user_id)))
        return nil, "ai.conversation_invalid"
    end

    local ok_model, model_err = check_model(user_id, model_id)

    if not ok_model then
        return nil, model_err
    end

    local tx_error
    local conversation_id

    local tx_callback = function ()
        local res, err = sqlite:execute(
            "INSERT INTO conversations (kind, created_at) VALUES ('ai', ?)",
            os.time())

        if res ~= sqlite.DONE then
            tx_error = "ai.create_failed"
            logs:write("error", string.format(
                "[services/ai/conversation.lua] Не удалось создать диалог. user_id: %d, код: %s, ошибка: %s",
                    user_id, tostring(res), tostring(err or sqlite:errmsg())))
            error(tx_error)
        end

        conversation_id = sqlite.db:last_insert_rowid()

        local mres, merr = sqlite:execute(
            "INSERT INTO conversation_members (conversation_id, user_id) VALUES (?, ?)",
            conversation_id, user_id)

        if mres ~= sqlite.DONE then
            tx_error = "ai.create_failed"
            logs:write("error", string.format(
                "[services/ai/conversation.lua] Не удалось добавить участника. conversation_id: %d, user_id: %d, ошибка: %s",
                    conversation_id, user_id, tostring(merr or sqlite:errmsg())))
            error(tx_error)
        end

        local ares, aerr = sqlite:execute([[
            INSERT INTO ai_conversations (conversation_id, user_id, model_id, include_userdata, spent, created_at)
            VALUES (?, ?, ?, 1, 0, ?)
        ]], conversation_id, user_id, model_id, os.time())

        if ares ~= sqlite.DONE then
            tx_error = "ai.create_failed"
            logs:write("error", string.format(
                "[services/ai/conversation.lua] Не удалось создать ИИ-диалог. conversation_id: %d, ошибка: %s",
                    conversation_id, tostring(aerr or sqlite:errmsg())))
            error(tx_error)
        end
    end

    local ok, err = transaction("services/ai/conversation.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/ai/conversation.lua] Ошибка создания ИИ-диалога. user_id: %d, model_id: %d, ошибка: %s",
                user_id, model_id, tostring(tx_error or err)))
        return nil, tx_error or "ai.create_failed"
    end

    logs:write("info", string.format(
        "[services/ai/conversation.lua] Создан ИИ-диалог. user_id: %d, conversation_id: %d, model_id: %d",
            user_id, conversation_id, model_id))

    return conversation_id
end

local set_model = function (user_id, conversation_id, model_id)
    local row, err = get_row(user_id, conversation_id)

    if not row then
        return nil, err
    end

    local ok_model, model_err = check_model(user_id, model_id)

    if not ok_model then
        return nil, model_err
    end

    local res, uerr = sqlite:execute(
        "UPDATE ai_conversations SET model_id = ? WHERE conversation_id = ? AND user_id = ?",
        model_id, conversation_id, user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/ai/conversation.lua] Не удалось сменить модель. conversation_id: %d, model_id: %d, ошибка: %s",
                conversation_id, model_id, tostring(uerr or sqlite:errmsg())))
        return nil, "ai.model_failed"
    end

    logs:write("info", string.format(
        "[services/ai/conversation.lua] Модель ИИ-диалога изменена. user_id: %d, conversation_id: %d, model_id: %d",
            user_id, conversation_id, model_id))

    return true
end

local set_userdata = function (user_id, conversation_id, include_userdata)
    local row, err = get_row(user_id, conversation_id)

    if not row then
        return nil, err
    end

    if type(include_userdata) ~= "boolean" then
        logs:write("warning", string.format(
            "[services/ai/conversation.lua] Некорректный флаг данных игрока. user_id: %d, тип: %s",
                user_id, type(include_userdata)))
        return nil, "ai.settings_invalid"
    end

    local res, uerr = sqlite:execute(
        "UPDATE ai_conversations SET include_userdata = ? WHERE conversation_id = ? AND user_id = ?",
        include_userdata and 1 or 0, conversation_id, user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/ai/conversation.lua] Не удалось изменить флаг данных. conversation_id: %d, ошибка: %s",
                conversation_id, tostring(uerr or sqlite:errmsg())))
        return nil, "ai.settings_failed"
    end

    return true
end

local add_spent = function (conversation_id, amount)
    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0
        or type(amount) ~= "number" or amount < 0 or amount % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/ai/conversation.lua] Некорректные параметры трат. conversation_id: %s, amount: %s",
                tostring(conversation_id), tostring(amount)))
        return nil, "ai.conversation_invalid"
    end

    if amount == 0 then
        return true
    end

    local res, err = sqlite:execute(
        "UPDATE ai_conversations SET spent = spent + ? WHERE conversation_id = ?",
        amount, conversation_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/ai/conversation.lua] Не удалось учесть траты. conversation_id: %d, ошибка: %s",
                conversation_id, tostring(err or sqlite:errmsg())))
        return nil, "ai.conversation_invalid"
    end

    return true
end

local exports = {}

exports.get_row = get_row
exports.check_model = check_model
exports.create = create
exports.set_model = set_model
exports.set_userdata = set_userdata
exports.add_spent = add_spent

return exports