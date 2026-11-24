-- game/services/clans/create.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local user_pay = require("services.user.pay")
local hex_color = require("libs.hex_color")
local progress = require("services.clans.progress")

local valid_name = function (name)
    if type(name) ~= "string" then
        return nil
    end

    local trimmed = name:match("^%s*(.-)%s*$")

    if type(trimmed) ~= "string" or #trimmed < 2 or #trimmed > 32 then
        return nil
    end

    for i = 1, #trimmed do
        local byte = trimmed:byte(i)

        if byte < 32 or byte == 127 then
            return nil
        end
    end

    return trimmed
end

local create = function (user_id, name)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/clans/create.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    local clan_name = valid_name(name)

    if not clan_name then
        logs:write("warning", string.format(
            "[services/clans/create.lua] Некорректное название клана. user_id: %d, name: %s",
                user_id, tostring(name)))
        return nil, "clans.name_invalid"
    end

    local clan_id
    local tx_error

    local tx_callback = function ()
        local member_stmt, member_err = sqlite:prepare([[
            SELECT 1
            FROM clan_members
            WHERE user_id = ? AND role != 'ex'
            LIMIT 1
        ]])

        if not member_stmt then
            tx_error = "clans.create_failed"
            logs:write("error", string.format(
                "[services/clans/create.lua] Не удалось подготовить запрос членства. user_id: %d, ошибка: %s",
                    user_id, tostring(member_err or sqlite:errmsg())))
            error(tx_error)
        end

        member_stmt:bind_values(user_id)

        if member_stmt:step() == sqlite.ROW then
            tx_error = "clans.already_in_clan"
            logs:write("warning", string.format(
                "[services/clans/create.lua] Игрок уже состоит в клане. user_id: %d",
                    user_id))
            error(tx_error)
        end

        local name_stmt, name_err = sqlite:prepare([[
            SELECT id
            FROM clans
            WHERE name = ?
            LIMIT 1
        ]])

        if not name_stmt then
            tx_error = "clans.create_failed"
            logs:write("error", string.format(
                "[services/clans/create.lua] Не удалось подготовить запрос названия. user_id: %d, ошибка: %s",
                    user_id, tostring(name_err or sqlite:errmsg())))
            error(tx_error)
        end

        name_stmt:bind_values(clan_name)

        if name_stmt:step() == sqlite.ROW then
            tx_error = "clans.name_taken"
            logs:write("warning", string.format(
                "[services/clans/create.lua] Название клана занято. user_id: %d, name: %s",
                    user_id, clan_name))
            error(tx_error)
        end

        local paid, pay_err = user_pay(user_id, { gold = 1000 }, 1)

        if not paid then
            tx_error = pay_err or "clans.not_enough_resources"
            error(tx_error)
        end

        local conv_res, conv_err = sqlite:execute([[
            INSERT INTO conversations (kind, created_at)
            VALUES ('clan', ?)
        ]], os.time())

        if conv_res ~= sqlite.DONE then
            tx_error = "clans.create_failed"
            logs:write("error", string.format(
                "[services/clans/create.lua] Не удалось создать диалог чата. user_id: %d, код: %s, ошибка: %s",
                    user_id, tostring(conv_res), tostring(conv_err or sqlite:errmsg())))
            error(tx_error)
        end

        local conversation_id = sqlite.db:last_insert_rowid()

        if type(conversation_id) ~= "number" then
            tx_error = "clans.create_failed"
            logs:write("error", string.format(
                "[services/clans/create.lua] Не удалось получить id диалога. user_id: %d",
                    user_id))
            error(tx_error)
        end

        local member_res, member_ins_err = sqlite:execute([[
            INSERT INTO conversation_members (conversation_id, user_id)
            VALUES (?, ?)
        ]], conversation_id, user_id)

        if member_res ~= sqlite.DONE then
            tx_error = "clans.create_failed"
            logs:write("error", string.format(
                "[services/clans/create.lua] Не удалось добавить главу в чат. user_id: %d, код: %s, ошибка: %s",
                    user_id, tostring(member_res), tostring(member_ins_err or sqlite:errmsg())))
            error(tx_error)
        end

        local color = hex_color()
        local now = os.time()

        local clan_res, clan_ins_err = sqlite:execute([[
            INSERT INTO clans (name, leader_id, color, bank, chat_conversation_id, created_at)
            VALUES (?, ?, ?, 0, ?, ?)
        ]], clan_name, user_id, color, conversation_id, now)

        if clan_res ~= sqlite.DONE then
            tx_error = "clans.name_taken"
            logs:write("warning", string.format(
                "[services/clans/create.lua] Не удалось создать клан. user_id: %d, name: %s, код: %s, ошибка: %s",
                    user_id, clan_name, tostring(clan_res), tostring(clan_ins_err or sqlite:errmsg())))
            error(tx_error)
        end

        clan_id = sqlite.db:last_insert_rowid()

        if type(clan_id) ~= "number" then
            tx_error = "clans.create_failed"
            logs:write("error", string.format(
                "[services/clans/create.lua] Не удалось получить id клана. user_id: %d",
                    user_id))
            error(tx_error)
        end

        local leader_res, leader_err = sqlite:execute([[
            INSERT INTO clan_members (clan_id, user_id, role, contribution, joined_at)
            VALUES (?, ?, 'leader', 0, ?)
        ]], clan_id, user_id, now)

        if leader_res ~= sqlite.DONE then
            tx_error = "clans.create_failed"
            logs:write("error", string.format(
                "[services/clans/create.lua] Не удалось записать главу. user_id: %d, clan_id: %d, код: %s, ошибка: %s",
                    user_id, clan_id, tostring(leader_res), tostring(leader_err or sqlite:errmsg())))
            error(tx_error)
        end

        local ok_quests, quests_err = progress.init_quests(clan_id)

        if not ok_quests then
            tx_error = quests_err or "clans.create_failed"
            error(tx_error)
        end
    end

    local ok, tx_err = transaction("services/clans/create.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/clans/create.lua] Клан не создан. user_id: %d, name: %s, ошибка: %s",
                user_id, clan_name, tostring(tx_error or tx_err)))
        return nil, tx_error or "clans.create_failed"
    end

    logs:write("info", string.format(
        "[services/clans/create.lua] Клан создан. user_id: %d, clan_id: %d, name: %s",
            user_id, clan_id, clan_name))

    return {
        id = clan_id,
        name = clan_name
    } -- TODO: проверить реально ли эти данные нужны клиенту
end

return create