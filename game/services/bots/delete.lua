-- game/services/bots/delete.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local bots_store_get = require("services.bots.store.get")
local bots_store_is_busy = require("services.bots.store.is_busy")
local transaction = require("services.transaction")
local user_get_key = require("services.user.get_key")
local user_set_key = require("services.user.set_key")
local user_reset = require("services.user.reset")
local city_check = require("services.grid.city.check")
local city_remove = require("services.grid.city.remove")
local grid_get = require("services.grid.get")
local messages = require("rest.ws.modules.messages")
local neutral_id = require("states.grid.neutral").id

local delete = function (bot_id)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id < 1 then
        logs:write("warning",
            string.format("[services/bots/delete.lua] Некорректный bot_id. bot_id: %s, тип: %s",
                tostring(bot_id), type(bot_id)))
        return nil, "bots.id_invalid"
    end

    local bot, bot_err = bots_store_get(bot_id)

    if not bot then
        logs:write("warning",
            string.format("[services/bots/delete.lua] Бот не найден. bot_id: %d, ошибка: %s",
                bot_id, tostring(bot_err)))
        return nil, bot_err or "bots.not_found"
    end

    if bots_store_is_busy(bot.id) then
        logs:write("warning",
            string.format("[services/bots/delete.lua] Бот занят и не может быть удалён. bot_id: %d",
                bot.id))
        return nil, "bots.busy"
    end

    local user_id = bot.user_id
    local updated_cells = {}
    local tx_error

    local ok_tx, tx_err = transaction("services/bots/delete.lua", function ()
        local stmt, stmt_err = sqlite:prepare("SELECT x, y FROM cells WHERE user_id = ?")

        if not stmt then
            logs:write("error",
                string.format("[services/bots/delete.lua] Ошибка подготовки запроса клеток бота. user_id: %d, ошибка: %s",
                    user_id, tostring(stmt_err or sqlite:errmsg())))
            tx_error = stmt_err or "common.prepare_failed"
            error(tx_error)
        end

        stmt:bind_values(user_id)

        for row in stmt:nrows() do
            if type(row.x) == "number" and type(row.y) == "number" then
                updated_cells[#updated_cells + 1] = row.x
                updated_cells[#updated_cells + 1] = row.y
            end
        end

        local capital, capital_err = user_get_key(user_id, "capital_X, capital_Y", true)

        if not capital then
            if capital_err ~= "common.player_not_found" then
                logs:write("error",
                    string.format("[services/bots/delete.lua] Не удалось получить координаты столицы. user_id: %d, ошибка: %s",
                        user_id, tostring(capital_err)))
                tx_error = capital_err or "bots.delete_failed"
                error(tx_error)
            end
        else
            local x = capital[1]
            local y = capital[2]

            if type(x) == "number" and type(y) == "number" and city_check(x, y) then
                local ok_city, city_err = city_remove(x, y)

                if not ok_city then
                    logs:write("error",
                        string.format("[services/bots/delete.lua] Не удалось удалить столицу бота. user_id: %d, x: %d, y: %d, ошибка: %s",
                            user_id, x, y, tostring(city_err)))
                    tx_error = city_err or "bots.delete_failed"
                    error(tx_error)
                end
            end
        end

        local army_res = sqlite:execute([[
            UPDATE cells SET army_id = NULL, army_type = NULL, army_count = NULL, unit_timer = NULL
            WHERE army_id = ?
        ]], user_id)

        if army_res ~= sqlite.DONE then
            logs:write("error",
                string.format("[services/bots/delete.lua] Не удалось очистить армии бота на клетках. user_id: %d, ошибка: %s",
                    user_id, tostring(sqlite:errmsg())))
            tx_error = "bots.delete_failed"
            error(tx_error)
        end

        local invader_res = sqlite:execute("UPDATE cells SET invader_id = NULL WHERE invader_id = ?", user_id)

        if invader_res ~= sqlite.DONE then
            logs:write("error",
                string.format("[services/bots/delete.lua] Не удалось очистить invader_id бота на клетках. user_id: %d, ошибка: %s",
                    user_id, tostring(sqlite:errmsg())))
            tx_error = "bots.delete_failed"
            error(tx_error)
        end

        local inv_stmt, inv_err = sqlite:prepare(
            "SELECT invader_id FROM cells WHERE user_id = ? AND invader_id IS NOT NULL")

        if not inv_stmt then
            logs:write("error",
                string.format("[services/bots/delete.lua] Ошибка подготовки запроса захватчиков клеток бота. user_id: %d, ошибка: %s",
                    user_id, tostring(inv_err or sqlite:errmsg())))
            tx_error = inv_err or "common.prepare_failed"
            error(tx_error)
        end

        inv_stmt:bind_values(user_id)

        for row in inv_stmt:nrows() do
            local invader_id = row.invader_id

            if type(invader_id) == "number" and invader_id % 1 == 0 then
                local ok_inv, inv_set_err = user_set_key(
                    invader_id,
                    "captured_territories = MAX(captured_territories - 1, 0)"
                )

                if not ok_inv then
                    logs:write("error",
                        string.format("[services/bots/delete.lua] Не удалось обновить captured_territories захватчика. invader_id: %d, ошибка: %s",
                            invader_id, tostring(inv_set_err)))
                    tx_error = inv_set_err or "bots.delete_failed"
                    error(tx_error)
                end
            end
        end

        local owner_res = sqlite:execute([[
            UPDATE cells
            SET user_id = ?, invader_id = NULL,
                build_type = NULL, build_level = NULL, build_timer = NULL
            WHERE user_id = ?
        ]], neutral_id, user_id)

        if owner_res ~= sqlite.DONE then
            logs:write("error",
                string.format("[services/bots/delete.lua] Не удалось освободить клетки бота. user_id: %d, ошибка: %s",
                    user_id, tostring(sqlite:errmsg())))
            tx_error = "bots.delete_failed"
            error(tx_error)
        end

        if sqlite:execute("DELETE FROM market_lots WHERE seller_id = ?", user_id) ~= sqlite.DONE
            or sqlite:execute("DELETE FROM pact_requests WHERE sender_id = ? OR target_id = ?", user_id, user_id) ~= sqlite.DONE
            or sqlite:execute("DELETE FROM vassal_taxes WHERE lord_id = ? OR vassal_id = ?", user_id, user_id) ~= sqlite.DONE
            or sqlite:execute("DELETE FROM clan_members WHERE user_id = ?", user_id) ~= sqlite.DONE
            or sqlite:execute("DELETE FROM clan_bans WHERE user_id = ?", user_id) ~= sqlite.DONE
            or sqlite:execute("DELETE FROM conversation_members WHERE user_id = ?", user_id) ~= sqlite.DONE
            or sqlite:execute("DELETE FROM user_quests WHERE user_id = ?", user_id) ~= sqlite.DONE
            or sqlite:execute("DELETE FROM user_quests_used WHERE user_id = ?", user_id) ~= sqlite.DONE
            or sqlite:execute("DELETE FROM user_quests_once WHERE user_id = ?", user_id) ~= sqlite.DONE
            or sqlite:execute("DELETE FROM user_quest_state WHERE user_id = ?", user_id) ~= sqlite.DONE
            or sqlite:execute("DELETE FROM user_stats WHERE user_id = ?", user_id) ~= sqlite.DONE
            or sqlite:execute("DELETE FROM ai_conversations WHERE user_id = ?", user_id) ~= sqlite.DONE
            or sqlite:execute("DELETE FROM ai_usage WHERE user_id = ?", user_id) ~= sqlite.DONE
        then
            logs:write("error",
                string.format("[services/bots/delete.lua] Ошибка очистки связанных таблиц бота. user_id: %d, ошибка: %s",
                    user_id, tostring(sqlite:errmsg())))
            tx_error = "bots.delete_failed"
            error(tx_error)
        end

        local ok_reset, reset_err = user_reset(user_id)

        if not ok_reset then
            logs:write("error",
                string.format("[services/bots/delete.lua] Не удалось сбросить данные пользователя бота. user_id: %d, ошибка: %s",
                    user_id, tostring(reset_err)))
            tx_error = reset_err or "bots.delete_failed"
            error(tx_error)
        end

        local res_user = sqlite:execute("DELETE FROM users WHERE id = ?", user_id)

        if res_user ~= sqlite.DONE then
            logs:write("error",
                string.format("[services/bots/delete.lua] Не удалось удалить запись пользователя бота. user_id: %d, ошибка: %s",
                    user_id, tostring(sqlite:errmsg())))
            tx_error = "bots.delete_failed"
            error(tx_error)
        end

        local res_bots = sqlite:execute("DELETE FROM bots WHERE id = ?", bot.id)

        if res_bots ~= sqlite.DONE then
            logs:write("error",
                string.format("[services/bots/delete.lua] Не удалось удалить запись бота. bot_id: %d, ошибка: %s",
                    bot.id, tostring(sqlite:errmsg())))
            tx_error = "bots.delete_failed"
            error(tx_error)
        end

        local res_logs = sqlite:execute("DELETE FROM bot_logs WHERE bot_id = ?", bot.id)

        if res_logs ~= sqlite.DONE then
            logs:write("error",
                string.format("[services/bots/delete.lua] Не удалось удалить логи бота. bot_id: %d, ошибка: %s",
                    bot.id, tostring(sqlite:errmsg())))
            tx_error = "bots.delete_failed"
            error(tx_error)
        end
    end)

    if not ok_tx then
        logs:write("error",
            string.format("[services/bots/delete.lua] Транзакция удаления бота не выполнена. bot_id: %d, user_id: %d, ошибка: %s",
                bot.id, user_id, tostring(tx_error or tx_err)))
        return nil, tx_error or "bots.delete_failed"
    end

    for i = 1, #updated_cells, 2 do
        local cell = grid_get(updated_cells[i], updated_cells[i + 1])

        if cell then
            messages.send_visible("cell_update", cell, cell.x, cell.y)
        end
    end

    logs:write("info",
        string.format("[services/bots/delete.lua] Бот удалён. bot_id: %d, user_id: %d, освобождено клеток: %d",
            bot.id, user_id, #updated_cells / 2))

    return true
end

return delete