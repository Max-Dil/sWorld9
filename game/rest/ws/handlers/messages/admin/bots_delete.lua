-- game/rest/ws/handlers/messages/admin/bots_delete.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local admin_check = require("services.user.admin.check")
local bots_store = require("services.bots.store")
local transaction = require("services.transaction")
local user_reset = require("services.user.reset")
local city_check = require("services.grid.city.check")
local city_remove = require("services.grid.city.remove")
local grid_get = require("services.grid.get")
local messages = require("rest.ws.modules.messages")
local neutral_id = require("states.grid.neutral").id

local cleanup_cells = function (user_id)
    local army_sql = [[
        UPDATE cells SET army_id = NULL, army_type = NULL, army_count = NULL, unit_timer = NULL
        WHERE army_id = ?
    ]]

    local army_res = sqlite:execute(army_sql, user_id)

    if army_res ~= sqlite.DONE then
        return nil, "bots.delete_failed"
    end

    local invader_res = sqlite:execute("UPDATE cells SET invader_id = NULL WHERE invader_id = ?", user_id)

    if invader_res ~= sqlite.DONE then
        return nil, "bots.delete_failed"
    end

    local stmt, err = sqlite:prepare(
        "SELECT invader_id FROM cells WHERE user_id = ? AND invader_id IS NOT NULL")

    if not stmt then
        return nil, err or "common.prepare_failed"
    end

    stmt:bind_values(user_id)

    for row in stmt:nrows() do
        local invader_id = row.invader_id

        if type(invader_id) == "number" and invader_id % 1 == 0 then
            local res = sqlite:execute([[
                UPDATE users SET captured_territories = MAX(captured_territories - 1, 0)
                WHERE id = ?
            ]], invader_id)

            if res ~= sqlite.DONE then
                return nil, "bots.delete_failed"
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
        return nil, "bots.delete_failed"
    end

    return true
end

local cleanup_capital = function (user_id)
    local stmt, err = sqlite:prepare("SELECT capital_X, capital_Y FROM users WHERE id = ?")

    if not stmt then
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(user_id)

    if stmt:step() ~= sqlite.ROW then
        return true
    end

    local x = stmt:get_value(0)
    local y = stmt:get_value(1)

    if type(x) ~= "number" or type(y) ~= "number" then
        return true
    end

    if city_check(x, y) then
        local ok_city, city_err = city_remove(x, y)

        if not ok_city then
            return nil, city_err or "bots.delete_failed"
        end
    end

    return true, x, y
end

local cleanup_tables = function (user_id)
    local statements = {
        { "DELETE FROM market_lots WHERE seller_id = ?", 1 },
        { "DELETE FROM pact_requests WHERE sender_id = ? OR target_id = ?", 2 },
        { "DELETE FROM vassal_taxes WHERE lord_id = ? OR vassal_id = ?", 2 },
        { "DELETE FROM clan_members WHERE user_id = ?", 1 },
        { "DELETE FROM clan_bans WHERE user_id = ?", 1 },
        { "DELETE FROM conversation_members WHERE user_id = ?", 1 },
        { "DELETE FROM user_quests WHERE user_id = ?", 1 },
        { "DELETE FROM user_quests_used WHERE user_id = ?", 1 },
        { "DELETE FROM user_quests_once WHERE user_id = ?", 1 },
        { "DELETE FROM user_quest_state WHERE user_id = ?", 1 },
        { "DELETE FROM user_stats WHERE user_id = ?", 1 },
        { "DELETE FROM ai_conversations WHERE user_id = ?", 1 },
        { "DELETE FROM ai_usage WHERE user_id = ?", 1 }
    }

    for i = 1, #statements do
        local res

        if statements[i][2] == 2 then
            res = sqlite:execute(statements[i][1], user_id, user_id)
        else
            res = sqlite:execute(statements[i][1], user_id)
        end

        if res ~= sqlite.DONE then
            return nil, "bots.delete_failed"
        end
    end

    return true
end

local delete = function (result, data, ws)
    local ok, err = admin_check(ws)

    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/admin/bots_delete.lua] Доступ запрещён. user_id: %s",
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

    if bots_store.is_busy(bot.id) then
        result.error = "bots.busy"
        return
    end

    local user_id = bot.user_id
    local updated_cells = {}
    local tx_error

    local tx_callback = function ()
        local stmt, stmt_err = sqlite:prepare("SELECT x, y FROM cells WHERE user_id = ?")

        if not stmt then
            tx_error = stmt_err or "common.prepare_failed"
            error(tx_error)
        end

        stmt:bind_values(user_id)

        for row in stmt:nrows() do
            if type(row.x) == "number" and type(row.y) == "number" then
                updated_cells[#updated_cells + 1] = { x = row.x, y = row.y }
            end
        end

        local ok_capital, capital_err = cleanup_capital(user_id)

        if not ok_capital then
            tx_error = capital_err
            error(tx_error)
        end

        local ok_cells, cells_err = cleanup_cells(user_id)

        if not ok_cells then
            tx_error = cells_err
            error(tx_error)
        end

        local ok_tables, tables_err = cleanup_tables(user_id)

        if not ok_tables then
            tx_error = tables_err
            error(tx_error)
        end

        local ok_reset, reset_err = user_reset(user_id)

        if not ok_reset then
            tx_error = reset_err or "bots.delete_failed"
            error(tx_error)
        end

        local res = sqlite:execute("DELETE FROM users WHERE id = ?", user_id)

        if res ~= sqlite.DONE then
            tx_error = "bots.delete_failed"
            error(tx_error)
        end

        local res_bots = sqlite:execute("DELETE FROM bots WHERE id = ?", bot.id)

        if res_bots ~= sqlite.DONE then
            tx_error = "bots.delete_failed"
            error(tx_error)
        end

        sqlite:execute("DELETE FROM bot_logs WHERE bot_id = ?", bot.id)
    end

    local ok_tx, tx_err = transaction("rest/ws/handlers/messages/admin/bots_delete.lua", tx_callback)

    if not ok_tx then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/admin/bots_delete.lua] Удаление бота не выполнено. admin_id: %d, bot_id: %d, ошибка: %s",
                admin_id, bot.id, tostring(tx_error or tx_err)))
        result.error = tx_error or "bots.delete_failed"
        return
    end

    for i = 1, #updated_cells do
        local cell = grid_get(updated_cells[i].x, updated_cells[i].y)

        if cell then
            messages.send_visible("cell_update", cell, cell.x, cell.y)
        end
    end

    result.data = { id = bot.id }

    logs:write("admin", string.format(
        "[admin/bots_delete] Администратор user_id: %d удалил бота. bot_id: %d, user_id: %d, освобождено клеток: %d",
            admin_id, bot.id, user_id, #updated_cells))
end

return delete