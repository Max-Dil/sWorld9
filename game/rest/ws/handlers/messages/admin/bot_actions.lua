-- game/rest/ws/handlers/messages/admin/bot_actions.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local admin_check = require("services.user.admin.check")
local bots_store = require("services.bots.store")
local good_logs = require("services.bots.good_logs")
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
local build_limits = require("services.grid.build.limits")
local unit_fields = require("services.grid.unit.fields")
local unit_limit = require("states.unit.limit")
local city_remove = require("services.grid.city.remove")

local SCOPE = "rest/ws/handlers/messages/admin/bot_actions.lua"
local MAX_UNDO = 50

local reverse_resource = function (user_id, entry)
    local columns = {
        good_energy = "energy",
        good_coins = "money",
        good_wood = "wood",
        good_stone = "stone",
        good_iron = "iron",
        good_gold = "gold"
    }

    local column = columns[entry.act]
    local amount = entry.payload.amount

    if not column then
        return nil, "unsupported"
    end

    if type(amount) ~= "number" or amount < 1 then
        return nil, "payload_invalid"
    end

    local ok, err = user_set_key(user_id,
        column .. " = MAX(" .. column .. " - ?, 0)", { amount })

    if not ok then
        return nil, err or "user.update_failed"
    end

    return true
end

local reverse_all = function (user_id, entry)
    local amount = entry.payload.amount

    if type(amount) ~= "number" or amount < 1 then
        return nil, "payload_invalid"
    end

    local ok, err = user_set_key(user_id, [[
        money = MAX(money - ?, 0), energy = MAX(energy - ?, 0),
        wood = MAX(wood - ?, 0), stone = MAX(stone - ?, 0),
        iron = MAX(iron - ?, 0), gold = MAX(gold - ?, 0)
    ]], { amount, amount, amount, amount, amount, amount })

    if not ok then
        return nil, err or "user.update_failed"
    end

    return true
end

local reverse_price = function (user_id, entry)
    local prev = entry.payload.prev

    if type(prev) ~= "number" then
        return nil, "payload_invalid"
    end

    local ok, err = user_set_key(user_id, "creation_cost = ?", { prev })

    if not ok then
        return nil, err or "user.update_failed"
    end

    return true
end

local reverse_create_cell = function (user_id, entry)
    local x = entry.payload.x
    local y = entry.payload.y

    if type(x) ~= "number" or type(y) ~= "number" then
        return nil, "payload_invalid"
    end

    local exists = cell_check(x, y)

    if not exists then
        return true
    end

    local owner, owner_err = grid_get_key(x, y, "user_id")

    if owner == nil then
        return nil, owner_err or "grid.cell_not_found"
    end

    if owner ~= user_id then
        return nil, "bots.undo_conflict"
    end

    local removed, err = cell_remove(x, y, user_id)

    if not removed then
        return nil, err or "grid.cell_remove_failed"
    end

    return true
end

local reverse_create_unit = function (user_id, entry)
    local p = entry.payload
    local x = p.x
    local y = p.y
    local army_type = p.army_type
    local count = p.count

    if type(x) ~= "number" or type(y) ~= "number"
        or type(army_type) ~= "number" or type(count) ~= "number" then
        return nil, "payload_invalid"
    end

    local tx_error
    local tx_callback = function ()
        if p.is_merge == true and type(p.prev_count) == "number" then
            local ok, err = grid_set_key(x, y, "army_count = ?", p.prev_count)

            if not ok then
                tx_error = err or "unit.update_failed"
                error(tx_error)
            end
        else
            local ok, err = grid_set_key(x, y,
                "army_id = NULL, army_type = NULL, army_count = NULL, unit_timer = NULL", {})

            if not ok then
                tx_error = err or "unit.update_failed"
                error(tx_error)
            end

            local count_ok, count_err = user_set_key(user_id, unit_fields.sub_max[army_type], count)

            if not count_ok then
                tx_error = count_err or "user.update_failed"
                error(tx_error)
            end

            local need_space = count * (unit_limit[army_type] or 0)

            if need_space > 0 then
                local mil_ok, mil_err = user_set_key(user_id,
                    "military = MAX(military - ?, 0)", need_space)

                if not mil_ok then
                    tx_error = mil_err or "user.update_failed"
                    error(tx_error)
                end
            end

            local squads_res = sqlite:execute(
                "UPDATE users SET count_squads = MAX(count_squads - 1, 0) WHERE id = ?", user_id)

            if squads_res ~= sqlite.DONE then
                tx_error = "user.update_failed"
                error(tx_error)
            end
        end
    end

    local ok, err = transaction(SCOPE, tx_callback)

    if not ok then
        return nil, tx_error or tostring(err)
    end

    return true
end

local reverse_demolish = function (user_id, entry)
    local p = entry.payload
    local x = p.x
    local y = p.y
    local build_type = p.build_type
    local level = p.prev_level

    if type(x) ~= "number" or type(y) ~= "number"
        or type(build_type) ~= "number" or type(level) ~= "number" then
        return nil, "payload_invalid"
    end

    local created, err = build_create(x, y, build_type, level)

    if not created then
        return nil, err or "build.create_failed"
    end

    return true
end

local reverse_create_building = function (user_id, entry)
    local p = entry.payload
    local x = p.x
    local y = p.y

    if type(x) ~= "number" or type(y) ~= "number" then
        return nil, "payload_invalid"
    end

    local has_build = build_check(x, y)

    if not has_build then
        return true
    end

    local removed, err = build_remove(x, y)

    if not removed then
        return nil, err or "build.remove_failed"
    end

    return true
end

local reverse_level = function (user_id, entry)
    local p = entry.payload
    local x = p.x
    local y = p.y
    local prev_level = p.prev_level

    if type(x) ~= "number" or type(y) ~= "number" or type(prev_level) ~= "number" then
        return nil, "payload_invalid"
    end

    local data, get_err = build_get(x, y)

    if not data then
        return nil, get_err or "build.not_found"
    end

    if data.build_level == prev_level then
        return true
    end

    local tx_error
    local tx_callback = function ()
        local ok, err = grid_set_key(x, y, "build_level = ?", prev_level)

        if not ok then
            tx_error = err or "build.update_failed"
            error(tx_error)
        end

        local ok_limits, limits_err = build_limits.diff(SCOPE, data.user_id,
            data.build_type, data.build_level, prev_level)

        if not ok_limits then
            tx_error = limits_err or "user.update_failed"
            error(tx_error)
        end
    end

    local ok, err = transaction(SCOPE, tx_callback)

    if not ok then
        return nil, tx_error or tostring(err)
    end

    return true
end

local reverse_create_city = function (user_id, entry)
    local x = entry.payload.x
    local y = entry.payload.y

    if type(x) ~= "number" or type(y) ~= "number" then
        return nil, "payload_invalid"
    end

    local removed, err = city_remove(x, y)

    if not removed then
        if err == "city.not_found" then
            return true
        end

        return nil, err or "city.remove_failed"
    end

    return true
end

local reverse_remove_city = function (user_id, entry)
    local p = entry.payload

    if type(p.x) ~= "number" or type(p.y) ~= "number" or type(p.name) ~= "string" then
        return nil, "payload_invalid"
    end

    local res, err = sqlite:execute(
        "INSERT OR IGNORE INTO cities (x, y, city_name) VALUES (?, ?, ?)", p.x, p.y, p.name)

    if res ~= sqlite.DONE then
        return nil, err or "city.create_failed"
    end

    return true
end

local reversers = {
    good_energy = reverse_resource,
    good_coins = reverse_resource,
    good_wood = reverse_resource,
    good_stone = reverse_resource,
    good_iron = reverse_resource,
    good_gold = reverse_resource,
    good_all = reverse_all,
    reset_cell_price = reverse_price,
    create_cell = reverse_create_cell,
    create_unit = reverse_create_unit,
    create_building = reverse_create_building,
    upgrade_building = reverse_level,
    downgrade_building = reverse_level,
    demolish_building = reverse_demolish,
    create_city = reverse_create_city,
    remove_city = reverse_remove_city
}

local undo_one = function (bot_user_id, entry)
    if entry.act == "remove_cell" then
        return nil, "bots.undo_impossible"
    end

    local reverser = reversers[entry.act]

    if not reverser then
        return nil, "bots.undo_unsupported"
    end

    local ok, err = reverser(bot_user_id, entry)

    if not ok then
        return nil, err or "bots.undo_failed"
    end

    return true
end

local require_admin = function (result, ws, scope)
    local ok, err = admin_check(ws)

    if not ok then
        logs:write("warning", string.format(
            "[%s] Доступ запрещён. user_id: %s",
                scope, tostring(ws and ws.user_id)))
        result.error = err or "admin.access_denied"
        return nil
    end

    return ws.incognito and ws.original_user_id or ws.user_id
end

local require_bot = function (result, data)
    if type(data.id) ~= "number" or data.id % 1 ~= 0 or data.id < 1 then
        result.error = "bots.id_invalid"
        return nil
    end

    local bot, bot_err = bots_store.get(data.id)

    if not bot then
        result.error = bot_err or "bots.not_found"
        return nil
    end

    return bot
end

local list = function (result, data, ws)
    local admin_id = require_admin(result, ws, SCOPE .. ":list")

    if not admin_id then
        return
    end

    local bot = require_bot(result, data)

    if not bot then
        return
    end

    local entries, list_err = good_logs.list(bot.id, data.page, data.limit)

    if not entries then
        logs:write("warning", string.format(
            "[%s] Не удалось прочитать действия бота. admin_id: %d, bot_id: %d, ошибка: %s",
                SCOPE, admin_id, bot.id, tostring(list_err)))
        result.error = list_err
        return
    end

    result.data = entries

    logs:write("admin", string.format(
        "[admin/bot_actions] Администратор user_id: %d запросил действия бота. bot_id: %d, страница: %d, всего: %d",
            admin_id, bot.id, entries.page, entries.total))
end

local undo = function (result, data, ws)
    local admin_id = require_admin(result, ws, SCOPE .. ":undo")

    if not admin_id then
        return
    end

    local bot = require_bot(result, data)

    if not bot then
        return
    end

    local count = data.count

    if type(count) ~= "number" or count % 1 ~= 0 or count < 1 or count > MAX_UNDO then
        result.error = "bots.count_invalid"
        return
    end

    local entries, pick_err = good_logs.last_actions(bot.id, count)

    if not entries then
        result.error = pick_err or "bots.log_read_failed"
        return
    end

    if #entries == 0 then
        result.error = "bots.nothing_to_undo"
        return
    end

    local undone = {}
    local failed = {}

    for i = 1, #entries do
        local entry = entries[i]
        local ok, err = undo_one(bot.user_id, entry)

        if ok then
            undone[#undone + 1] = entry.seq
        else
            failed[#failed + 1] = {
                seq = entry.seq,
                act = entry.act,
                error = err or "bots.undo_failed"
            }
        end
    end

    good_logs.log_action(bot.id, "undo", {
        seqs = undone,
        count = #undone,
        failed = #failed,
        admin_id = admin_id
    })

    result.data = {
        undone = #undone,
        failed = failed
    }

    logs:write("admin", string.format(
        "[admin/bot_actions] Администратор user_id: %d отменил действия бота. bot_id: %d, отменено: %d, ошибок: %d",
            admin_id, bot.id, #undone, #failed))
end

local actions_handler = function (result, data, ws)
    if type(data) ~= "table" then
        result.error = "common.data_invalid"
        return
    end

    local op = data.op

    if op == nil or op == "list" then
        list(result, data, ws)
    elseif op == "undo" then
        undo(result, data, ws)
    else
        result.error = "bots.op_invalid"
    end
end

return actions_handler