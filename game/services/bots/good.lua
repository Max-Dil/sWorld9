-- game/services/bots/good.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local sqlite = require("db.sqlite.sqlite")
local user_set_key = require("services.user.set_key")
local user_get_key = require("services.user.get_key")
local grid_get_key = require("services.grid.get_key")
local grid_set_key = require("services.grid.set_key")
local cell_check = require("services.grid.cell.check")
local cell_create = require("services.grid.cell.create")
local cell_remove = require("services.grid.cell.remove")
local build_get = require("services.grid.build.get")
local build_create = require("services.grid.build.create")
local build_remove = require("services.grid.build.remove")
local build_limits = require("services.grid.build.limits")
local build_type_id = require("states.build.type_id")
local unit_fields = require("services.grid.unit.fields")
local unit_limit = require("states.unit.limit")
local city_check = require("services.grid.city.check")
local city_remove = require("services.grid.city.remove")
local transaction = require("services.transaction")
local neutral_id = require("states.grid.neutral").id
local good_logs = require("services.bots.good_logs")

local SCOPE = "services/bots/good.lua"
local CHUNK_SIZE = 64
local MAX_CHUNK_CELLS = 600

local amount_valid = function (amount)
    return type(amount) == "number" and amount % 1 == 0 and amount >= 1 and amount <= 10000
end

local coord_valid = function (value)
    return type(value) == "number" and value % 1 == 0 and math.abs(value) <= 1000000
end

local build_level_valid = function (level)
    return type(level) == "number" and level % 1 == 0 and level >= 1 and level <= 5
end

local name_valid = function (name)
    return type(name) == "string" and #name >= 1 and #name <= 48
        and name:match("^[%z\1-\31]") == nil
end

local resolve_bot = function (user_id)
    local bot_id, err = good_logs.user_bot_id(user_id)

    if not bot_id then
        logs:write("error", string.format(
            "[%s] Действие читерского инструмента без бота отклонено. user_id: %s, ошибка: %s",
                SCOPE, tostring(user_id), tostring(err)))
        return nil, err or "bots.not_found"
    end

    return bot_id
end

local fail_log = function (name, user_id, reason)
    logs:write("warning", string.format(
        "[%s] Инструмент %s отклонён. user_id: %s, причина: %s",
            SCOPE, name, tostring(user_id), tostring(reason)))
end

local grant_resource = function (column, action_id)
    return function (user_id, action)
        local amount = action.amount

        if not amount_valid(amount) then
            fail_log(action_id, user_id, "bot.amount_invalid")
            return false, "bot.amount_invalid"
        end

        local bot_id, bot_err = resolve_bot(user_id)

        if not bot_id then
            return false, bot_err
        end

        local updated, set_err = user_set_key(user_id, column .. " = " .. column .. " + ?", { amount })

        if not updated then
            logs:write("error", string.format(
                "[%s] Не удалось выдать ресурс боту. user_id: %d, колонка: %s, amount: %d, ошибка: %s",
                    SCOPE, user_id, column, amount, tostring(set_err)))
            return false, set_err or "bots.good_failed"
        end

        good_logs.log_action(bot_id, action_id, { amount = amount })

        return true
    end
end

local good_energy = grant_resource("energy", "good_energy")
local good_coins = grant_resource("money", "good_coins")
local good_wood = grant_resource("wood", "good_wood")
local good_stone = grant_resource("stone", "good_stone")
local good_iron = grant_resource("iron", "good_iron")
local good_gold = grant_resource("gold", "good_gold")

local good_all = function (user_id, action)
    local amount = action.amount

    if not amount_valid(amount) then
        fail_log("good_all", user_id, "bot.amount_invalid")
        return false, "bot.amount_invalid"
    end

    local bot_id, bot_err = resolve_bot(user_id)

    if not bot_id then
        return false, bot_err
    end

    local updated, set_err = user_set_key(user_id,
        "money = money + ?, energy = energy + ?, wood = wood + ?, stone = stone + ?, iron = iron + ?, gold = gold + ?",
        { amount, amount, amount, amount, amount, amount })

    if not updated then
        logs:write("error", string.format(
            "[%s] Не удалось выдать все ресурсы боту. user_id: %d, amount: %d, ошибка: %s",
                SCOPE, user_id, amount, tostring(set_err)))
        return false, set_err or "bots.good_failed"
    end

    good_logs.log_action(bot_id, "good_all", { amount = amount })

    return true
end

local reset_cell_price = function (user_id)
    local bot_id, bot_err = resolve_bot(user_id)

    if not bot_id then
        return false, bot_err
    end

    local prev, prev_err = user_get_key(user_id, "creation_cost")

    if prev == nil then
        logs:write("error", string.format(
            "[%s] Не удалось прочитать цену клетки бота. user_id: %d, ошибка: %s",
                SCOPE, user_id, tostring(prev_err)))
        return false, prev_err or "common.player_not_found"
    end

    local updated, set_err = user_set_key(user_id, "creation_cost = ?", { 1.0 })

    if not updated then
        logs:write("error", string.format(
            "[%s] Не удалось сбросить цену клетки бота. user_id: %d, ошибка: %s",
                SCOPE, user_id, tostring(set_err)))
        return false, set_err or "bots.good_failed"
    end

    good_logs.log_action(bot_id, "reset_cell_price", { prev = prev })

    return true
end

local read_cell = function (user_id, action)
    local x = action.x
    local y = action.y

    if not coord_valid(x) or not coord_valid(y) then
        fail_log("read_cell", user_id, "bot.coord_invalid")
        return false, "bot.coord_invalid"
    end

    local row, get_err = grid_get_key(x, y,
        "user_id, invader_id, wood, stone, iron, gold, build_type, build_level, army_id, army_type, army_count", true)

    if not row then
        return false, get_err or "grid.cell_not_found"
    end

    local cell = {
        x = x,
        y = y,
        user_id = row[1],
        invader_id = row[2],
        wood = row[3],
        stone = row[4],
        iron = row[5],
        gold = row[6],
        build_type = row[7],
        build_level = row[8],
        army_id = row[9],
        army_type = row[10],
        army_count = row[11]
    }

    local ok, encoded = pcall(cjson.encode, cell)

    if not ok or type(encoded) ~= "string" then
        logs:write("error", string.format(
            "[%s] Не удалось закодировать клетку для бота. x: %d, y: %d, ошибка: %s",
                SCOPE, x, y, tostring(encoded)))
        return false, "bots.encode_failed"
    end

    return true, encoded
end

local capital_of = function (user_id)
    local row, err = user_get_key(user_id, "capital_X, capital_Y", true)

    if not row or type(row[1]) ~= "number" or type(row[2]) ~= "number" then
        logs:write("warning", string.format(
            "[%s] У бота нет столицы. user_id: %d, ошибка: %s",
                SCOPE, user_id, tostring(err)))
        return nil, "bots.no_capital"
    end

    return row[1], row[2]
end

local nearest_enemy_cell = function (user_id)
    local cx, cy = capital_of(user_id)

    if not cx then
        return false, cy
    end

    local stmt, err = sqlite:prepare([[
        SELECT x, y, user_id
        FROM cells
        WHERE user_id IS NOT NULL AND user_id <> ? AND user_id <> ?
        ORDER BY (x - ?) * (x - ?) + (y - ?) * (y - ?) ASC
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[%s] Не удалось подготовить поиск ближайшей чужой клетки. user_id: %d, ошибка: %s",
                SCOPE, user_id, tostring(err or sqlite:errmsg())))
        return false, "common.prepare_failed"
    end

    stmt:bind_values(user_id, neutral_id, cx, cx, cy, cy)
    local res = stmt:step()

    if res == sqlite.ROW then
        local cell = {
            x = stmt:get_value(0),
            y = stmt:get_value(1),
            user_id = stmt:get_value(2)
        }

        local ok, encoded = pcall(cjson.encode, cell)

        if not ok or type(encoded) ~= "string" then
            return false, "bots.encode_failed"
        end

        return true, encoded
    elseif res == sqlite.DONE then
        return false, "bots.no_enemy"
    end

    logs:write("error", string.format(
        "[%s] Ошибка поиска ближайшей чужой клетки. user_id: %d, код: %s, ошибка: %s",
            SCOPE, user_id, tostring(res), tostring(sqlite:errmsg())))

    return false, "common.execute_failed"
end

local nearest_enemy_capital = function (user_id)
    local cx, cy = capital_of(user_id)

    if not cx then
        return false, cy
    end

    local stmt, err = sqlite:prepare([[
        SELECT c.x, c.y, c.user_id, u.username
        FROM cells c
        LEFT JOIN users u ON u.id = c.user_id
        WHERE c.build_type = ? AND c.user_id IS NOT NULL AND c.user_id <> ? AND c.user_id <> ?
        ORDER BY (c.x - ?) * (c.x - ?) + (c.y - ?) * (c.y - ?) ASC
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[%s] Не удалось подготовить поиск ближайшей чужой столицы. user_id: %d, ошибка: %s",
                SCOPE, user_id, tostring(err or sqlite:errmsg())))
        return false, "common.prepare_failed"
    end

    stmt:bind_values(build_type_id.capital, user_id, neutral_id, cx, cx, cy, cy)
    local res = stmt:step()

    if res == sqlite.ROW then
        local cell = {
            x = stmt:get_value(0),
            y = stmt:get_value(1),
            user_id = stmt:get_value(2),
            username = stmt:get_value(3)
        }

        local ok, encoded = pcall(cjson.encode, cell)

        if not ok or type(encoded) ~= "string" then
            return false, "bots.encode_failed"
        end

        return true, encoded
    elseif res == sqlite.DONE then
        return false, "bots.no_enemy_capital"
    end

    logs:write("error", string.format(
        "[%s] Ошибка поиска ближайшей чужой столицы. user_id: %d, код: %s, ошибка: %s",
            SCOPE, user_id, tostring(res), tostring(sqlite:errmsg())))

    return false, "common.execute_failed"
end

local read_chunk = function (user_id, action)
    local chunk_x = action.chunk_x
    local chunk_y = action.chunk_y

    if not coord_valid(chunk_x) or not coord_valid(chunk_y) then
        fail_log("read_chunk", user_id, "bot.coord_invalid")
        return false, "bot.coord_invalid"
    end

    local min_x = chunk_x * CHUNK_SIZE
    local min_y = chunk_y * CHUNK_SIZE
    local max_x = min_x + CHUNK_SIZE - 1
    local max_y = min_y + CHUNK_SIZE - 1

    local stmt, err = sqlite:prepare([[
        SELECT x, y, user_id, invader_id, build_type, build_level, army_id, army_type, army_count
        FROM cells
        WHERE x >= ? AND x <= ? AND y >= ? AND y <= ?
        ORDER BY y, x
        LIMIT ?
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[%s] Не удалось подготовить чтение чанка. chunk_x: %d, chunk_y: %d, ошибка: %s",
                SCOPE, chunk_x, chunk_y, tostring(err or sqlite:errmsg())))
        return false, "common.prepare_failed"
    end

    stmt:bind_values(min_x, max_x, min_y, max_y, MAX_CHUNK_CELLS + 1)

    local cells = {}
    local truncated = false

    for row in stmt:nrows() do
        if #cells >= MAX_CHUNK_CELLS then
            truncated = true
            break
        end

        cells[#cells + 1] = {
            x = row.x,
            y = row.y,
            user_id = row.user_id,
            invader_id = row.invader_id,
            build_type = row.build_type,
            build_level = row.build_level,
            army_id = row.army_id,
            army_type = row.army_type,
            army_count = row.army_count
        }
    end

    local payload = {
        chunk_x = chunk_x,
        chunk_y = chunk_y,
        truncated = truncated,
        cells = cells
    }

    local ok, encoded = pcall(cjson.encode, payload)

    if not ok or type(encoded) ~= "string" then
        logs:write("error", string.format(
            "[%s] Не удалось закодировать чанк для бота. chunk_x: %d, chunk_y: %d, ошибка: %s",
                SCOPE, chunk_x, chunk_y, tostring(encoded)))
        return false, "bots.encode_failed"
    end

    return true, encoded
end

local create_cell = function (user_id, action)
    local x = action.x
    local y = action.y

    if not coord_valid(x) or not coord_valid(y) then
        fail_log("create_cell", user_id, "bot.coord_invalid")
        return false, "bot.coord_invalid"
    end

    local bot_id, bot_err = resolve_bot(user_id)

    if not bot_id then
        return false, bot_err
    end

    local exists = cell_check(x, y)

    if exists then
        fail_log("create_cell", user_id, "grid.cell_exists")
        return false, "grid.cell_exists"
    end

    local created, create_err = cell_create(x, y, user_id, 0, 0, 0, 0, nil)

    if not created then
        logs:write("error", string.format(
            "[%s] Не удалось создать клетку боту. user_id: %d, x: %d, y: %d, ошибка: %s",
                SCOPE, user_id, x, y, tostring(create_err)))
        return false, create_err or "grid.cell_create_failed"
    end

    good_logs.log_action(bot_id, "create_cell", { x = x, y = y })

    return true
end

local create_unit = function (user_id, action)
    local x = action.x
    local y = action.y
    local army_type = action.army_type
    local count = action.count

    if not coord_valid(x) or not coord_valid(y) then
        fail_log("create_unit", user_id, "bot.coord_invalid")
        return false, "bot.coord_invalid"
    end

    if type(army_type) ~= "number" or unit_fields.columns[army_type] == nil then
        fail_log("create_unit", user_id, "unit.army_type_unknown")
        return false, "unit.army_type_unknown"
    end

    if not amount_valid(count) then
        fail_log("create_unit", user_id, "bot.amount_invalid")
        return false, "bot.amount_invalid"
    end

    local bot_id, bot_err = resolve_bot(user_id)

    if not bot_id then
        return false, bot_err
    end

    local exists = cell_check(x, y)

    if not exists then
        fail_log("create_unit", user_id, "grid.cell_not_found")
        return false, "grid.cell_not_found"
    end

    local row, row_err = grid_get_key(x, y, "army_id, army_type, army_count", true)

    if not row then
        return false, row_err or "grid.cell_not_found"
    end

    local prev_id = row[1]
    local prev_type = row[2]
    local prev_count = row[3]

    local final_count = count
    local is_merge = false

    if type(prev_id) == "number" and type(prev_type) == "number" and type(prev_count) == "number" then
        if prev_id ~= user_id or prev_type ~= army_type then
            fail_log("create_unit", user_id, "unit.army_exists")
            return false, "unit.army_exists"
        end

        is_merge = true
        final_count = prev_count + count
    end

    local need_space = count * (unit_limit[army_type] or 0)

    local tx_error
    local tx_callback = function ()
        local set_ok, set_err = grid_set_key(x, y,
            "army_id = ?, army_type = ?, army_count = ?, unit_timer = NULL",
            { user_id, army_type, final_count })

        if not set_ok then
            tx_error = set_err or "unit.create_failed"
            logs:write("error", string.format(
                "[%s] Не удалось создать армию боту. user_id: %d, x: %d, y: %d, ошибка: %s",
                    SCOPE, user_id, x, y, tostring(set_err)))
            error(tx_error)
        end

        if not is_merge then
            local squads_res, squads_err = sqlite:execute(
                "UPDATE users SET count_squads = count_squads + 1 WHERE id = ?", user_id)

            if squads_res ~= sqlite.DONE then
                tx_error = "user.update_failed"
                logs:write("error", string.format(
                    "[%s] Не удалось увеличить счётчик отрядов бота. user_id: %d, ошибка: %s",
                        SCOPE, user_id, tostring(squads_err or sqlite:errmsg())))
                error(tx_error)
            end
        end

        local count_ok, count_err = user_set_key(user_id, unit_fields.add[army_type], count)

        if not count_ok then
            tx_error = count_err or "user.update_failed"
            logs:write("error", string.format(
                "[%s] Не удалось обновить счётчик юнитов бота. user_id: %d, army_type: %d, ошибка: %s",
                    SCOPE, user_id, army_type, tostring(count_err)))
            error(tx_error)
        end

        if need_space > 0 then
            local mil_ok, mil_err = user_set_key(user_id, "military = military + ?", need_space)

            if not mil_ok then
                tx_error = mil_err or "user.update_failed"
                logs:write("error", string.format(
                    "[%s] Не удалось обновить военное место бота. user_id: %d, need_space: %d, ошибка: %s",
                        SCOPE, user_id, need_space, tostring(mil_err)))
                error(tx_error)
            end
        end
    end

    local ok, tx_err = transaction(SCOPE, tx_callback)

    if not ok then
        return false, tx_error or tostring(tx_err) or "unit.create_failed"
    end

    good_logs.log_action(bot_id, "create_unit", {
        x = x,
        y = y,
        army_type = army_type,
        count = count,
        prev_id = prev_id,
        prev_type = prev_type,
        prev_count = prev_count,
        is_merge = is_merge
    })

    return true
end

local create_building = function (user_id, action)
    local x = action.x
    local y = action.y
    local build_type = action.build_type
    local level = action.level

    if not coord_valid(x) or not coord_valid(y) then
        fail_log("create_building", user_id, "bot.coord_invalid")
        return false, "bot.coord_invalid"
    end

    if type(build_type) ~= "number" or build_type % 1 ~= 0
        or build_type < 0 or build_type > build_type_id.gunner then
        fail_log("create_building", user_id, "build.type_unknown")
        return false, "build.type_unknown"
    end

    if not build_level_valid(level) then
        fail_log("create_building", user_id, "build.level_invalid")
        return false, "build.level_invalid"
    end

    local bot_id, bot_err = resolve_bot(user_id)

    if not bot_id then
        return false, bot_err
    end

    local created, create_err = build_create(x, y, build_type, level)

    if not created then
        logs:write("error", string.format(
            "[%s] Не удалось создать здание боту. user_id: %d, x: %d, y: %d, build_type: %d, уровень: %d, ошибка: %s",
                SCOPE, user_id, x, y, build_type, level, tostring(create_err)))
        return false, create_err or "build.create_failed"
    end

    good_logs.log_action(bot_id, "create_building", {
        x = x,
        y = y,
        build_type = build_type,
        level = level
    })

    return true
end

local upgrade_building = function (user_id, action)
    local x = action.x
    local y = action.y

    if not coord_valid(x) or not coord_valid(y) then
        fail_log("upgrade_building", user_id, "bot.coord_invalid")
        return false, "bot.coord_invalid"
    end

    local bot_id, bot_err = resolve_bot(user_id)

    if not bot_id then
        return false, bot_err
    end

    local data, get_err = build_get(x, y)

    if not data then
        fail_log("upgrade_building", user_id, get_err or "build.not_found")
        return false, "build.not_found"
    end

    local max_level = data.build_type == build_type_id.capital and 5 or 4

    if data.build_level >= max_level then
        fail_log("upgrade_building", user_id, "build.max_level")
        return false, "build.max_level"
    end

    local new_level = data.build_level + 1
    local ok_set, set_err = grid_set_key(x, y, "build_level = ?", new_level)

    if not ok_set then
        logs:write("error", string.format(
            "[%s] Не удалось улучшить здание бота. x: %d, y: %d, ошибка: %s",
                SCOPE, x, y, tostring(set_err)))
        return false, set_err or "build.upgrade_failed"
    end

    local ok_limits, limits_err = build_limits.diff(SCOPE, data.user_id, data.build_type, data.build_level, new_level)

    if not ok_limits then
        logs:write("error", string.format(
            "[%s] Не удалось пересчитать лимиты после улучшения. user_id: %s, ошибка: %s",
                SCOPE, tostring(data.user_id), tostring(limits_err)))
        return false, limits_err or "user.update_failed"
    end

    good_logs.log_action(bot_id, "upgrade_building", {
        x = x,
        y = y,
        build_type = data.build_type,
        prev_level = data.build_level
    })

    return true
end

local downgrade_building = function (user_id, action)
    local x = action.x
    local y = action.y

    if not coord_valid(x) or not coord_valid(y) then
        fail_log("downgrade_building", user_id, "bot.coord_invalid")
        return false, "bot.coord_invalid"
    end

    local bot_id, bot_err = resolve_bot(user_id)

    if not bot_id then
        return false, bot_err
    end

    local data, get_err = build_get(x, y)

    if not data then
        fail_log("downgrade_building", user_id, get_err or "build.not_found")
        return false, "build.not_found"
    end

    if data.build_level <= 1 then
        fail_log("downgrade_building", user_id, "build.min_level")
        return false, "build.min_level"
    end

    local new_level = data.build_level - 1
    local ok_set, set_err = grid_set_key(x, y, "build_level = ?", new_level)

    if not ok_set then
        logs:write("error", string.format(
            "[%s] Не удалось ухудшить здание бота. x: %d, y: %d, ошибка: %s",
                SCOPE, x, y, tostring(set_err)))
        return false, set_err or "build.downgrade_failed"
    end

    local ok_limits, limits_err = build_limits.diff(SCOPE, data.user_id, data.build_type, data.build_level, new_level)

    if not ok_limits then
        logs:write("error", string.format(
            "[%s] Не удалось пересчитать лимиты после ухудшения. user_id: %s, ошибка: %s",
                SCOPE, tostring(data.user_id), tostring(limits_err)))
        return false, limits_err or "user.update_failed"
    end

    good_logs.log_action(bot_id, "downgrade_building", {
        x = x,
        y = y,
        build_type = data.build_type,
        prev_level = data.build_level
    })

    return true
end

local demolish_building = function (user_id, action)
    local x = action.x
    local y = action.y

    if not coord_valid(x) or not coord_valid(y) then
        fail_log("demolish_building", user_id, "bot.coord_invalid")
        return false, "bot.coord_invalid"
    end

    local bot_id, bot_err = resolve_bot(user_id)

    if not bot_id then
        return false, bot_err
    end

    local data, get_err = build_get(x, y)

    if not data then
        fail_log("demolish_building", user_id, get_err or "build.not_found")
        return false, "build.not_found"
    end

    if data.build_type == build_type_id.capital then
        fail_log("demolish_building", user_id, "build.capital_protected")
        return false, "build.capital_protected"
    end

    local removed, remove_err = build_remove(x, y)

    if not removed then
        logs:write("error", string.format(
            "[%s] Не удалось снести здание бота. x: %d, y: %d, ошибка: %s",
                SCOPE, x, y, tostring(remove_err)))
        return false, remove_err or "build.remove_failed"
    end

    good_logs.log_action(bot_id, "demolish_building", {
        x = x,
        y = y,
        build_type = data.build_type,
        prev_level = data.build_level
    })

    return true
end

local remove_cell = function (user_id, action)
    local x = action.x
    local y = action.y

    if not coord_valid(x) or not coord_valid(y) then
        fail_log("remove_cell", user_id, "bot.coord_invalid")
        return false, "bot.coord_invalid"
    end

    local bot_id, bot_err = resolve_bot(user_id)

    if not bot_id then
        return false, bot_err
    end

    local build_type = grid_get_key(x, y, "build_type")

    if build_type == build_type_id.capital then
        fail_log("remove_cell", user_id, "build.capital_protected")
        return false, "build.capital_protected"
    end

    local removed, remove_err = cell_remove(x, y, user_id)

    if not removed then
        logs:write("error", string.format(
            "[%s] Не удалось удалить клетку бота. x: %d, y: %d, ошибка: %s",
                SCOPE, x, y, tostring(remove_err)))
        return false, remove_err or "grid.cell_remove_failed"
    end

    good_logs.log_action(bot_id, "remove_cell", { x = x, y = y })

    return true
end

local create_city = function (user_id, action)
    local x = action.x
    local y = action.y
    local name = action.name

    if not coord_valid(x) or not coord_valid(y) then
        fail_log("create_city", user_id, "bot.coord_invalid")
        return false, "bot.coord_invalid"
    end

    if not name_valid(name) then
        fail_log("create_city", user_id, "bots.city_name_invalid")
        return false, "bots.city_name_invalid"
    end

    local bot_id, bot_err = resolve_bot(user_id)

    if not bot_id then
        return false, bot_err
    end

    local exists = cell_check(x, y)

    if not exists then
        fail_log("create_city", user_id, "grid.cell_not_found")
        return false, "grid.cell_not_found"
    end

    local city_exists = city_check(x, y)

    if city_exists then
        fail_log("create_city", user_id, "city.exists")
        return false, "city.exists"
    end

    local res, err = sqlite:execute(
        "INSERT INTO cities (x, y, city_name) VALUES (?, ?, ?)", x, y, name)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[%s] Не удалось создать город боту. x: %d, y: %d, ошибка: %s",
                SCOPE, x, y, tostring(err or sqlite:errmsg())))
        return false, "city.create_failed"
    end

    good_logs.log_action(bot_id, "create_city", { x = x, y = y, name = name })

    return true
end

local remove_city = function (user_id, action)
    local x = action.x
    local y = action.y

    if not coord_valid(x) or not coord_valid(y) then
        fail_log("remove_city", user_id, "bot.coord_invalid")
        return false, "bot.coord_invalid"
    end

    local bot_id, bot_err = resolve_bot(user_id)

    if not bot_id then
        return false, bot_err
    end

    local stmt, err = sqlite:prepare("SELECT city_name FROM cities WHERE x = ? AND y = ?")

    if not stmt then
        logs:write("error", string.format(
            "[%s] Не удалось подготовить чтение города. x: %d, y: %d, ошибка: %s",
                SCOPE, x, y, tostring(err or sqlite:errmsg())))
        return false, "common.prepare_failed"
    end

    stmt:bind_values(x, y)

    if stmt:step() ~= sqlite.ROW then
        fail_log("remove_city", user_id, "city.not_found")
        return false, "city.not_found"
    end

    local name = stmt:get_value(0)

    local removed, remove_err = city_remove(x, y)

    if not removed then
        logs:write("error", string.format(
            "[%s] Не удалось удалить город бота. x: %d, y: %d, ошибка: %s",
                SCOPE, x, y, tostring(remove_err)))
        return false, remove_err or "city.remove_failed"
    end

    good_logs.log_action(bot_id, "remove_city", { x = x, y = y, name = name })

    return true
end

local actions = {
    good_energy = good_energy,
    good_coins = good_coins,
    good_wood = good_wood,
    good_stone = good_stone,
    good_iron = good_iron,
    good_gold = good_gold,
    good_all = good_all,
    reset_cell_price = reset_cell_price,
    read_cell = read_cell,
    nearest_enemy_cell = nearest_enemy_cell,
    nearest_enemy_capital = nearest_enemy_capital,
    read_chunk = read_chunk,
    create_cell = create_cell,
    create_unit = create_unit,
    create_building = create_building,
    upgrade_building = upgrade_building,
    downgrade_building = downgrade_building,
    demolish_building = demolish_building,
    remove_cell = remove_cell,
    create_city = create_city,
    remove_city = remove_city
}

local exports = {}

exports.actions = actions

exports.handler = function (act)
    return actions[act]
end

return exports