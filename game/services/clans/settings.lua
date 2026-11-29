-- game/services/clans/settings.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")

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

local valid_private = function (value)
    if value == nil then
        return nil
    end

    if value == true or value == 1 then
        return 1
    end

    if value == false or value == 0 then
        return 0
    end

    if type(value) == "number" and value % 1 == 0 then
        if value == 1 then
            return 1
        end
        if value == 0 then
            return 0
        end
    end

    return -1
end

local settings = function (user_id, name, private)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id == 0 then
        logs:write("warning", string.format(
            "[services/clans/settings.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    local clan_name = valid_name(name)

    if name ~= nil and not clan_name then
        logs:write("warning", string.format(
            "[services/clans/settings.lua] Некорректное название клана. user_id: %d, name: %s",
                user_id, tostring(name)))
        return nil, "clans.name_invalid"
    end

    local private_value = valid_private(private)

    if private_value == -1 then
        logs:write("warning", string.format(
            "[services/clans/settings.lua] Некорректный флаг приватности. user_id: %d, private: %s",
                user_id, tostring(private)))
        return nil, "clans.private_invalid"
    end

    if name == nil and private == nil then
        logs:write("warning", string.format(
            "[services/clans/settings.lua] Нет изменений в настройках. user_id: %d",
                user_id))
        return nil, "clans.settings_empty"
    end

    local clan_id
    local tx_error

    local tx_callback = function ()
        local actor_stmt, actor_err = sqlite:prepare([[
            SELECT clan_id, role
            FROM clan_members
            WHERE user_id = ? AND role != 'ex'
            LIMIT 1
        ]])

        if not actor_stmt then
            tx_error = "clans.settings_failed"
            logs:write("error", string.format(
                "[services/clans/settings.lua] Не удалось подготовить запрос актора. user_id: %d, ошибка: %s",
                    user_id, tostring(actor_err or sqlite:errmsg())))
            error(tx_error)
        end

        actor_stmt:bind_values(user_id)

        if actor_stmt:step() ~= sqlite.ROW then
            tx_error = "clans.not_in_clan"
            logs:write("warning", string.format(
                "[services/clans/settings.lua] Игрок не состоит в клане. user_id: %d",
                    user_id))
            error(tx_error)
        end

        clan_id = actor_stmt:get_value(0)
        local actor_role = actor_stmt:get_value(1)

        if actor_role ~= "leader" then
            tx_error = "clans.no_permission"
            logs:write("warning", string.format(
                "[services/clans/settings.lua] Настройки меняет только глава. user_id: %d, роль: %s",
                    user_id, tostring(actor_role)))
            error(tx_error)
        end

        if clan_name then
            local name_stmt, name_err = sqlite:prepare([[
                SELECT id
                FROM clans
                WHERE name = ?
                LIMIT 1
            ]])

            if not name_stmt then
                tx_error = "clans.settings_failed"
                logs:write("error", string.format(
                    "[services/clans/settings.lua] Не удалось подготовить запрос названия. user_id: %d, ошибка: %s",
                        user_id, tostring(name_err or sqlite:errmsg())))
                error(tx_error)
            end

            name_stmt:bind_values(clan_name)

            local name_res = name_stmt:step()

            if name_res == sqlite.ROW and name_stmt:get_value(0) ~= clan_id then
                tx_error = "clans.name_taken"
                logs:write("warning", string.format(
                    "[services/clans/settings.lua] Название клана занято. user_id: %d, name: %s",
                        user_id, clan_name))
                error(tx_error)
            elseif name_res ~= sqlite.ROW and name_res ~= sqlite.DONE then
                tx_error = "clans.settings_failed"
                logs:write("error", string.format(
                    "[services/clans/settings.lua] Ошибка чтения названия. user_id: %d, код: %s",
                        user_id, tostring(name_res)))
                error(tx_error)
            end

            local renamed, rename_err = sqlite:execute([[
                UPDATE clans
                SET name = ?
                WHERE id = ?
            ]], clan_name, clan_id)

            if renamed ~= sqlite.DONE then
                tx_error = "clans.settings_failed"
                logs:write("error", string.format(
                    "[services/clans/settings.lua] Не удалось переименовать клан. user_id: %d, clan_id: %d, код: %s, ошибка: %s",
                        user_id, clan_id, tostring(renamed), tostring(rename_err or sqlite:errmsg())))
                error(tx_error)
            end
        end

        if private_value ~= nil then
            local updated, update_err = sqlite:execute([[
                UPDATE clans
                SET private = ?
                WHERE id = ?
            ]], private_value, clan_id)

            if updated ~= sqlite.DONE then
                tx_error = "clans.settings_failed"
                logs:write("error", string.format(
                    "[services/clans/settings.lua] Не удалось изменить приватность. user_id: %d, clan_id: %d, код: %s, ошибка: %s",
                        user_id, clan_id, tostring(updated), tostring(update_err or sqlite:errmsg())))
                error(tx_error)
            end
        end
    end

    local ok, tx_err = transaction("services/clans/settings.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/clans/settings.lua] Настройки не применены. user_id: %d, ошибка: %s",
                user_id, tostring(tx_error or tx_err)))
        return nil, tx_error or "clans.settings_failed"
    end

    logs:write("info", string.format(
        "[services/clans/settings.lua] Настройки клана изменены. user_id: %d, clan_id: %d, name: %s, private: %s",
            user_id, clan_id, tostring(clan_name), tostring(private_value)))

    return true
end

return settings