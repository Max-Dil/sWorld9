-- game/rest/ws/handlers/messages/admin/bot_actions.lua
local logs = require("luhtp.logs")
local admin_check = require("services.user.admin.check")
local bots_store_get = require("services.bots.store.get")
local good_list = require("services.bots.good.list")
local good_last_actions = require("services.bots.good.last_actions")
local good_log_action = require("services.bots.good.log_action")
local transaction = require("services.transaction")
local user_set_key = require("services.user.set_key")
local grid_set_key = require("services.grid.set_key")
local grid_get_key = require("services.grid.get_key")
local cell_check = require("services.grid.cell.check")
local cell_remove = require("services.grid.cell.remove")
local build_check = require("services.grid.build.check")
local build_get = require("services.grid.build.get")
local build_create = require("services.grid.build.create")
local build_remove = require("services.grid.build.remove")
local build_limits_diff = require("services.grid.build.limits.diff")
local unit_fields = require("services.grid.unit.fields.constants")
local unit_limit = require("states.unit.limit")
local city_remove = require("services.grid.city.remove")
local city_restore = require("services.grid.city.restore")

local bot_actions = function (result, data, ws)
    if type(data) ~= "table" then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/admin/bot_actions.lua] Некорректный тип data. Тип: %s",
                type(data)))
        result.error = "common.data_invalid"
        return
    end

    local op = data.op

    if op ~= nil and op ~= "list" and op ~= "undo" then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/admin/bot_actions.lua] Неизвестная операция. op: %s",
                tostring(op)))
        result.error = "bots.op_invalid"
        return
    end

    local admin_ok, admin_err = admin_check(ws)

    if not admin_ok then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/admin/bot_actions.lua] Доступ запрещён. user_id: %s, op: %s",
                tostring(ws.user_id), tostring(op)))
        result.error = admin_err or "admin.access_denied"
        return
    end

    local admin_id = ws.incognito and ws.original_user_id or ws.user_id

    if type(data.id) ~= "number" or data.id % 1 ~= 0 or data.id < 1 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/admin/bot_actions.lua] Некорректный id бота. admin_id: %d, id: %s, Тип: %s",
                admin_id, tostring(data.id), type(data.id)))
        result.error = "bots.id_invalid"
        return
    end

    local bot, bot_err = bots_store_get(data.id)

    if not bot then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/admin/bot_actions.lua] Бот не найден. admin_id: %d, bot_id: %d, ошибка: %s",
                admin_id, data.id, tostring(bot_err)))
        result.error = bot_err or "bots.not_found"
        return
    end

    if op == nil or op == "list" then
        local page = data.page
        local limit = data.limit

        if page ~= nil and (type(page) ~= "number" or page % 1 ~= 0 or page < 1) then
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/admin/bot_actions.lua] Некорректный номер страницы. admin_id: %d, page: %s",
                    admin_id, tostring(page)))
            result.error = "admin.page_invalid"
            return
        end

        if limit ~= nil and (type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1) then
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/admin/bot_actions.lua] Некорректный лимит страницы. admin_id: %d, limit: %s",
                    admin_id, tostring(limit)))
            result.error = "admin.limit_invalid"
            return
        end

        local entries, list_err = good_list(bot.id, page, limit)

        if not entries then
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/admin/bot_actions.lua] Не удалось прочитать действия бота. admin_id: %d, bot_id: %d, ошибка: %s",
                    admin_id, bot.id, tostring(list_err)))
            result.error = list_err or "bots.log_read_failed"
            return
        end

        result.data = entries

        logs:write("admin",
            string.format("[rest/ws/handlers/messages/admin/bot_actions.lua] Администратор запросил действия бота. admin_id: %d, bot_id: %d, страница: %d, всего: %d",
                admin_id, bot.id, entries.page, entries.total))
        return
    end

    local count = data.count

    if type(count) ~= "number" or count % 1 ~= 0 or count < 1 or count > 50 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/admin/bot_actions.lua] Некорректное количество отмен. admin_id: %d, bot_id: %d, count: %s",
                admin_id, bot.id, tostring(count)))
        result.error = "bots.count_invalid"
        return
    end

    local entries, pick_err = good_last_actions(bot.id, count)

    if not entries then
        logs:write("error",
            string.format("[rest/ws/handlers/messages/admin/bot_actions.lua] Не удалось получить последние действия бота. admin_id: %d, bot_id: %d, ошибка: %s",
                admin_id, bot.id, tostring(pick_err)))
        result.error = pick_err or "bots.log_read_failed"
        return
    end

    local total_entries = #entries

    if total_entries == 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/admin/bot_actions.lua] Нет действий для отмены. admin_id: %d, bot_id: %d",
                admin_id, bot.id))
        result.error = "bots.nothing_to_undo"
        return
    end

    local bot_user_id = bot.user_id
    local undone = {}
    local undone_count = 0
    local failed = {}
    local failed_count = 0
    local all_args

    for i = 1, total_entries do
        local entry = entries[i]
        local act = entry.act
        local p = entry.payload
        local ok, err

        if act == "remove_cell" then
            err = "bots.undo_impossible"
        elseif type(p) ~= "table" then
            err = "payload_invalid"
        elseif act == "good_energy" or act == "good_coins" or act == "good_wood"
            or act == "good_stone" or act == "good_iron" or act == "good_gold" then
            local amount = p.amount

            if type(amount) ~= "number" or amount < 1 then
                err = "payload_invalid"
            else
                local clause

                if act == "good_energy" then
                    clause = "energy = MAX(energy - ?, 0)"
                elseif act == "good_coins" then
                    clause = "money = MAX(money - ?, 0)"
                elseif act == "good_wood" then
                    clause = "wood = MAX(wood - ?, 0)"
                elseif act == "good_stone" then
                    clause = "stone = MAX(stone - ?, 0)"
                elseif act == "good_iron" then
                    clause = "iron = MAX(iron - ?, 0)"
                else
                    clause = "gold = MAX(gold - ?, 0)"
                end

                ok, err = user_set_key(bot_user_id, clause, amount)

                if not ok then
                    err = err or "user.update_failed"
                end
            end
        elseif act == "good_all" then
            local amount = p.amount

            if type(amount) ~= "number" or amount < 1 then
                err = "payload_invalid"
            else
                if not all_args then
                    all_args = { amount, amount, amount, amount, amount, amount }
                else
                    all_args[1] = amount
                    all_args[2] = amount
                    all_args[3] = amount
                    all_args[4] = amount
                    all_args[5] = amount
                    all_args[6] = amount
                    all_args[7] = nil
                end

                ok, err = user_set_key(bot_user_id, [[
                    money = MAX(money - ?, 0), energy = MAX(energy - ?, 0),
                    wood = MAX(wood - ?, 0), stone = MAX(stone - ?, 0),
                    iron = MAX(iron - ?, 0), gold = MAX(gold - ?, 0)
                ]], all_args)

                if not ok then
                    err = err or "user.update_failed"
                end
            end
        elseif act == "reset_cell_price" then
            local prev = p.prev

            if type(prev) ~= "number" then
                err = "payload_invalid"
            else
                ok, err = user_set_key(bot_user_id, "creation_cost = ?", prev)

                if not ok then
                    err = err or "user.update_failed"
                end
            end
        elseif act == "create_cell" then
            local x = p.x
            local y = p.y

            if type(x) ~= "number" or type(y) ~= "number" then
                err = "payload_invalid"
            else
                local exists = cell_check(x, y)

                if not exists then
                    ok = true
                else
                    local owner, owner_err = grid_get_key(x, y, "user_id")

                    if owner == nil then
                        err = owner_err or "grid.cell_not_found"
                    elseif owner ~= bot_user_id then
                        err = "bots.undo_conflict"
                    else
                        ok, err = cell_remove(x, y, bot_user_id)

                        if not ok then
                            err = err or "grid.cell_remove_failed"
                        end
                    end
                end
            end
        elseif act == "create_unit" then
            local x = p.x
            local y = p.y
            local army_type = p.army_type
            local unit_count = p.count

            if type(x) ~= "number" or type(y) ~= "number"
                or type(army_type) ~= "number" or type(unit_count) ~= "number" then
                err = "payload_invalid"
            else
                local tx_error
                local tx_ok, tx_err = transaction("rest/ws/handlers/messages/admin/bot_actions.lua", function ()
                    if p.is_merge == true and type(p.prev_count) == "number" then
                        local merge_ok, merge_err = grid_set_key(x, y, "army_count = ?", p.prev_count)

                        if not merge_ok then
                            tx_error = merge_err or "unit.update_failed"
                            error(tx_error)
                        end
                    else
                        local clear_ok, clear_err = grid_set_key(x, y,
                            "army_id = NULL, army_type = NULL, army_count = NULL, unit_timer = NULL")

                        if not clear_ok then
                            tx_error = clear_err or "unit.update_failed"
                            error(tx_error)
                        end

                        local count_ok, count_err = user_set_key(bot_user_id, unit_fields.sub_max[army_type], unit_count)

                        if not count_ok then
                            tx_error = count_err or "user.update_failed"
                            error(tx_error)
                        end

                        local need_space = unit_count * (unit_limit[army_type] or 0)

                        if need_space > 0 then
                            local mil_ok, mil_err = user_set_key(bot_user_id,
                                "military = MAX(military - ?, 0)", need_space)

                            if not mil_ok then
                                tx_error = mil_err or "user.update_failed"
                                error(tx_error)
                            end
                        end

                        local squads_ok, squads_err = user_set_key(bot_user_id,
                            "count_squads = MAX(count_squads - 1, 0)")

                        if not squads_ok then
                            tx_error = squads_err or "user.update_failed"
                            error(tx_error)
                        end
                    end
                end)

                if tx_ok then
                    ok = true
                else
                    err = tx_error or tostring(tx_err)
                end
            end
        elseif act == "create_building" then
            local x = p.x
            local y = p.y

            if type(x) ~= "number" or type(y) ~= "number" then
                err = "payload_invalid"
            else
                local has_build = build_check(x, y)

                if not has_build then
                    ok = true
                else
                    ok, err = build_remove(x, y)

                    if not ok then
                        err = err or "build.remove_failed"
                    end
                end
            end
        elseif act == "upgrade_building" or act == "downgrade_building" then
            local x = p.x
            local y = p.y
            local prev_level = p.prev_level

            if type(x) ~= "number" or type(y) ~= "number" or type(prev_level) ~= "number" then
                err = "payload_invalid"
            else
                local bdata, get_err = build_get(x, y)

                if not bdata then
                    err = get_err or "build.not_found"
                elseif bdata.build_level == prev_level then
                    ok = true
                else
                    local tx_error
                    local tx_ok, tx_err = transaction("rest/ws/handlers/messages/admin/bot_actions.lua", function ()
                        local lvl_ok, lvl_err = grid_set_key(x, y, "build_level = ?", prev_level)

                        if not lvl_ok then
                            tx_error = lvl_err or "build.update_failed"
                            error(tx_error)
                        end

                        local lim_ok, lim_err = build_limits_diff("rest/ws/handlers/messages/admin/bot_actions.lua",
                            bdata.user_id, bdata.build_type, bdata.build_level, prev_level)

                        if not lim_ok then
                            tx_error = lim_err or "user.update_failed"
                            error(tx_error)
                        end
                    end)

                    if tx_ok then
                        ok = true
                    else
                        err = tx_error or tostring(tx_err)
                    end
                end
            end
        elseif act == "demolish_building" then
            local x = p.x
            local y = p.y
            local build_type = p.build_type
            local level = p.prev_level

            if type(x) ~= "number" or type(y) ~= "number"
                or type(build_type) ~= "number" or type(level) ~= "number" then
                err = "payload_invalid"
            else
                ok, err = build_create(x, y, build_type, level)

                if not ok then
                    err = err or "build.create_failed"
                end
            end
        elseif act == "create_city" then
            local x = p.x
            local y = p.y

            if type(x) ~= "number" or type(y) ~= "number" then
                err = "payload_invalid"
            else
                local removed, rem_err = city_remove(x, y)

                if removed or rem_err == "city.not_found" then
                    ok = true
                else
                    err = rem_err or "city.remove_failed"
                end
            end
        elseif act == "remove_city" then
            if type(p.x) ~= "number" or type(p.y) ~= "number" or type(p.name) ~= "string" or p.name == "" then
                err = "payload_invalid"
            else
                ok, err = city_restore(p.x, p.y, p.name)

                if not ok then
                    err = err or "city.create_failed"
                end
            end
        else
            err = "bots.undo_unsupported"
        end

        if ok then
            undone_count = undone_count + 1
            undone[undone_count] = entry.seq
        else
            local fail_err = err or "bots.undo_failed"
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/admin/bot_actions.lua] Не удалось отменить действие бота. admin_id: %d, bot_id: %d, seq: %s, act: %s, ошибка: %s",
                    admin_id, bot.id, tostring(entry.seq), tostring(act), tostring(fail_err)))
            failed_count = failed_count + 1
            failed[failed_count] = {
                seq = entry.seq,
                act = act,
                error = fail_err
            }
        end
    end

    local _, log_err = good_log_action(bot.id, "undo", {
        seqs = undone,
        count = undone_count,
        failed = failed_count,
        admin_id = admin_id
    })

    if log_err then
        logs:write("error",
            string.format("[rest/ws/handlers/messages/admin/bot_actions.lua] Не удалось записать лог отмены действий бота. admin_id: %d, bot_id: %d, ошибка: %s",
                admin_id, bot.id, tostring(log_err)))
    end

    result.data = {
        undone = undone_count,
        failed = failed
    }

    logs:write("admin",
        string.format("[rest/ws/handlers/messages/admin/bot_actions.lua] Администратор отменил действия бота. admin_id: %d, bot_id: %d, отменено: %d, ошибок: %d",
            admin_id, bot.id, undone_count, failed_count))
end

return bot_actions