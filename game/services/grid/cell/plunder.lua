-- game/services/grid/cell/plunder.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local user_set_key = require("services.user.set_key")
local user_fields = require("services.user.fields.constants")
local build_type_id = require("states.build.type_id")
local resource_type_id = require("states.resource.type_id")

local default_tax = 20
local max_tax = 20

local plunder = function (lord_id, vassal_id, build_type, build_level, build_timer)
    if type(lord_id) ~= "number" or lord_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/cell/plunder.lua] Некорректный id захватчика. lord_id: %s",
                tostring(lord_id)))
        return nil, "common.user_id_invalid"
    end

    if type(vassal_id) ~= "number" or vassal_id % 1 ~= 0 or vassal_id == lord_id then
        logs:write("warning", string.format(
            "[services/grid/cell/plunder.lua] Некорректный id владельца клетки. lord_id: %d, vassal_id: %s",
                lord_id, tostring(vassal_id)))
        return nil, "common.user_id_invalid"
    end

    if type(build_type) ~= "number" or build_type ~= build_type_id.bank and build_type ~= build_type_id.warehouse then
        return nil
    end

    if type(build_level) ~= "number" or build_level % 1 ~= 0 or build_level < 1 then
        logs:write("warning", string.format(
            "[services/grid/cell/plunder.lua] Некорректный уровень здания. lord_id: %d, vassal_id: %d, build_level: %s",
                lord_id, vassal_id, tostring(build_level)))
        return nil, "grid.build_invalid"
    end

    if type(build_timer) == "number" and build_timer > os.time() then
        return nil
    end

    local stmt, err = sqlite:prepare([[
        SELECT v.money, v.wood, v.stone, v.iron, v.gold, v.limit_resources,
               l.money, l.wood, l.stone, l.iron, l.gold, l.limit_resources, l.limit_money,
               t.tax
        FROM users v
        LEFT JOIN users l ON l.id = ?
        LEFT JOIN vassal_taxes t ON t.lord_id = ? AND t.vassal_id = v.id
        WHERE v.id = ?
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/grid/cell/plunder.lua] Не удалось подготовить запрос. lord_id: %d, vassal_id: %d, ошибка: %s",
                lord_id, vassal_id, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(lord_id, lord_id, vassal_id)
    local res = stmt:step()

    if res == sqlite.DONE then
        logs:write("warning", string.format(
            "[services/grid/cell/plunder.lua] Владелец клетки не найден. lord_id: %d, vassal_id: %d",
                lord_id, vassal_id))
        return nil, "common.player_not_found"
    elseif res ~= sqlite.ROW then
        logs:write("error", string.format(
            "[services/grid/cell/plunder.lua] Ошибка чтения запасов. lord_id: %d, vassal_id: %d, код: %s, ошибка: %s",
                lord_id, vassal_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    local values = stmt:get_values()

    local vassal_money = values[1]
    local vassal_wood = values[2]
    local vassal_stone = values[3]
    local vassal_iron = values[4]
    local vassal_gold = values[5]
    local vassal_limit = values[6]
    local lord_money = values[7]
    local lord_wood = values[8]
    local lord_stone = values[9]
    local lord_iron = values[10]
    local lord_gold = values[11]
    local lord_limit = values[12]
    local lord_limit_money = values[13]
    local tax = values[14]

    if type(tax) ~= "number" or tax < 0 or tax > max_tax then
        tax = default_tax
    end

    if tax <= 0 then
        return nil
    end

    local take = function (stored)
        if type(stored) ~= "number" or stored <= 0 then
            return 0
        end

        local amount = math.floor(stored * tax / 100)

        if amount < 1 then
            return 0
        end

        if amount > stored then
            amount = math.floor(stored)
        end

        return amount
    end

    local loot = {}
    local vassal_set = {}
    local vassal_values = {}
    local lord_set = {}
    local lord_values = {}

    local add_loot = function (resource_id, stored, lord_free)
        local amount = take(stored)

        if amount < 1 then
            return
        end

        if type(lord_free) == "number" and amount > lord_free then
            amount = math.floor(lord_free)
        end

        if amount < 1 then
            return
        end

        local sub = user_fields.sub[resource_id]
        local add = user_fields.add[resource_id]

        if type(sub) ~= "string" or type(add) ~= "string" then
            logs:write("warning", string.format(
                "[services/grid/cell/plunder.lua] Неизвестный ресурс добычи. resource_id: %s",
                    tostring(resource_id)))
            return
        end

        vassal_set[#vassal_set + 1] = sub
        vassal_values[#vassal_values + 1] = amount
        lord_set[#lord_set + 1] = add
        lord_values[#lord_values + 1] = amount
        loot[user_fields.columns[resource_id]] = amount
    end

    if build_type == build_type_id.bank then
        local lord_free = nil

        if type(lord_limit_money) == "number" and type(lord_money) == "number" then
            lord_free = lord_limit_money - lord_money
        end

        add_loot(resource_type_id.money, vassal_money, lord_free)
    else
        local resources = {
            { resource_type_id.wood, vassal_wood, lord_wood },
            { resource_type_id.stone, vassal_stone, lord_stone },
            { resource_type_id.iron, vassal_iron, lord_iron },
            { resource_type_id.gold, vassal_gold, lord_gold }
        }

        for i = 1, #resources do
            local lord_free = nil

            if type(lord_limit) == "number" and type(resources[i][3]) == "number" then
                lord_free = lord_limit - resources[i][3]
            end

            add_loot(resources[i][1], resources[i][2], lord_free)
        end
    end

    if #vassal_set == 0 then
        return nil
    end

    local ok_vassal, vassal_err = user_set_key(vassal_id, table.concat(vassal_set, ", "), vassal_values)

    if not ok_vassal then
        logs:write("error", string.format(
            "[services/grid/cell/plunder.lua] Не удалось списать запасы у владельца. lord_id: %d, vassal_id: %d, ошибка: %s",
                lord_id, vassal_id, tostring(vassal_err)))
        return nil, vassal_err or "user.update_failed"
    end

    local ok_lord, lord_err = user_set_key(lord_id, table.concat(lord_set, ", "), lord_values)

    if not ok_lord then
        logs:write("error", string.format(
            "[services/grid/cell/plunder.lua] Не удалось начислить добычу захватчику. lord_id: %d, vassal_id: %d, ошибка: %s",
                lord_id, vassal_id, tostring(lord_err)))
        return nil, lord_err or "user.update_failed"
    end

    logs:write("info", string.format(
        "[services/grid/cell/plunder.lua] Захвачено хранилище. lord_id: %d, vassal_id: %d, build_type: %d, tax: %d, money: %d, wood: %d, stone: %d, iron: %d, gold: %d",
            lord_id, vassal_id, build_type, tax,
            loot.money or 0, loot.wood or 0, loot.stone or 0, loot.iron or 0, loot.gold or 0))

    return loot
end

return plunder
