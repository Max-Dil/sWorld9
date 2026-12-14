-- game/services/grid/build/factory.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local grid_set_key = require("services.grid.set_key")
local user_set_key = require("services.user.set_key")
local transaction = require("services.transaction")
local build_factory = require("states.build.factory")
local cell_fields = require("services.grid.cell.fields.constants")
local user_fields = require("services.user.fields.constants")
local clans_bonus = require("services.clans.bonus")
local clans_progress_add = require("services.clans.progress.add")
local premium_active = require("services.premium.active")
local premium_constants = require("services.premium.constants")

local row_aliases = {}
local invader_aliases = {}

for resource_id, column in pairs(cell_fields.columns) do
    row_aliases[resource_id] = "user_" .. column
    invader_aliases[resource_id] = "invader_" .. column
end

local get_user_state = function (states, user_id, limit_resources)
    local state = states[user_id]

    if not state then
        state = { limit_resources = limit_resources }
        states[user_id] = state
    elseif state.limit_resources == nil then
        state.limit_resources = limit_resources
    end

    return state
end

local get_user_value = function (state, resource_id, row, alias)
    local value = state[resource_id]

    if value == nil then
        value = row[alias]
        state[resource_id] = value
    end

    return value
end

local mine_resource = function (states, row, x, y, user_id, build_level, resource_id, amounts, premium_percent)
    local field = cell_fields.columns[resource_id]
    local user_field = row_aliases[resource_id]
    local invader_field = invader_aliases[resource_id]
    local cell_sub = cell_fields.sub[resource_id]
    local user_add = user_fields.add[resource_id]

    if type(field) ~= "string" or type(user_field) ~= "string" or type(invader_field) ~= "string"
        or type(cell_sub) ~= "string" or type(user_add) ~= "string" then
        logs:write("warning", string.format(
            "[services/grid/build/factory.lua] Неизвестный ресурс для здания. x: %d, y: %d, resource_id: %s",
                x, y, tostring(resource_id)))
        return false
    end

    if type(amounts) ~= "table"
        or type(amounts[build_level]) ~= "number"
        or amounts[build_level] < 1 then
        logs:write("warning", string.format(
            "[services/grid/build/factory.lua] Нет значения добычи для уровня здания. x: %d, y: %d, build_level: %d, resource_id: %s",
                x, y, build_level, tostring(resource_id)))
        return false
    end

    local amount = amounts[build_level]
    local deposit = row[field]
    local limit = row.limit_resources
    local owner_state = get_user_state(states, user_id, limit)
    local user_value = get_user_value(owner_state, resource_id, row, user_field)

    if type(deposit) ~= "number" or deposit < 0 then
        logs:write("warning", string.format(
            "[services/grid/build/factory.lua] Некорректное месторождение клетки. x: %d, y: %d, %s: %s",
                x, y, field, tostring(deposit)))
        return false
    end

    if type(user_value) ~= "number" or user_value < 0 then
        logs:write("warning", string.format(
            "[services/grid/build/factory.lua] Некорректное значение ресурса игрока. x: %d, y: %d, user_id: %d, %s: %s",
                x, y, user_id, user_field, tostring(user_value)))
        return false
    end

    if type(limit) ~= "number" or limit < 0 then
        logs:write("warning", string.format(
            "[services/grid/build/factory.lua] Некорректный лимит ресурсов игрока. x: %d, y: %d, user_id: %d, limit_resources: %s",
                x, y, user_id, tostring(limit)))
        return false
    end

    local bonus_percent = clans_bonus(row.clan_bank) + premium_percent
    local mined = math.floor(amount * (100 + bonus_percent) / 100)

    if mined > deposit then
        mined = deposit
    end

    local invader_id = row.invader_id
    local invader_state
    local invader_value
    local tax = 0

    if type(invader_id) == "number" and invader_id ~= user_id then
        local tax_rate = row.vassal_tax

        if type(tax_rate) ~= "number" or tax_rate % 1 ~= 0 or tax_rate < 0 or tax_rate > 20 then
            tax_rate = 20
        end

        tax = math.floor(mined * tax_rate / 100)

        if tax > 0 then
            invader_state = get_user_state(states, invader_id, row.invader_limit_resources)
            invader_value = get_user_value(invader_state, resource_id, row, invader_field)
            local invader_limit = invader_state.limit_resources

            if type(invader_value) == "number" and invader_value >= 0
                and type(invader_limit) == "number" and invader_limit >= 0 then
                local invader_space = invader_limit - invader_value

                if tax > invader_space then
                    tax = invader_space
                end
            else
                tax = 0
            end

            if tax < 0 then
                tax = 0
            end
        end
    end

    local space = limit - user_value
    local net = mined - tax

    if space <= 0 then
        return false
    end

    if net > space then
        net = space
        mined = net + tax
    end

    if net <= 0 or mined <= 0 then
        return false
    end

    local tx_error
    local tx_callback = function ()
        local ok_cell, cell_err = grid_set_key(x, y, cell_sub, { mined })

        if not ok_cell then
            tx_error = cell_err or "grid.update_failed"
            error(tx_error)
        end

        local ok_user, user_err = user_set_key(user_id, user_add, { net })

        if not ok_user then
            tx_error = user_err or "user.update_failed"
            error(tx_error)
        end

        if tax > 0 then
            local ok_tax, tax_err = user_set_key(invader_id, user_add, { tax })

            if not ok_tax then
                tx_error = tax_err or "user.update_failed"
                error(tx_error)
            end
        end

        clans_progress_add(user_id, "mine", mined)
    end

    local ok, tx_err = transaction("services/grid/build/factory.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/grid/build/factory.lua] Ошибка добычи ресурсов. x: %d, y: %d, user_id: %d, %s: %d, mined: %d, tax: %d, ошибка: %s",
                x, y, user_id, field, deposit, mined, tax, tostring(tx_error or tx_err)))
        return false
    end

    owner_state[resource_id] = user_value + net

    if tax > 0 then
        invader_state[resource_id] = invader_value + tax
    end

    return true
end

local factory = function ()
    local stmt, err = sqlite:prepare([[
        SELECT
            cells.x,
            cells.y,
            cells.user_id,
            cells.invader_id,
            cells.build_type,
            cells.build_level,
            cells.wood,
            cells.stone,
            cells.iron,
            cells.gold,
            users.wood AS user_wood,
            users.stone AS user_stone,
            users.iron AS user_iron,
            users.gold AS user_gold,
            users.limit_resources,
            users.is_premium AS user_is_premium,
            users.premium_until AS user_premium_until,
            invader.wood AS invader_wood,
            invader.stone AS invader_stone,
            invader.iron AS invader_iron,
            invader.gold AS invader_gold,
            invader.limit_resources AS invader_limit_resources,
            vassal_taxes.tax AS vassal_tax,
            clans.bank AS clan_bank
        FROM cells
        LEFT JOIN users ON users.id = cells.user_id
        LEFT JOIN users invader ON invader.id = cells.invader_id
        LEFT JOIN vassal_taxes ON vassal_taxes.lord_id = cells.invader_id
            AND vassal_taxes.vassal_id = cells.user_id
        LEFT JOIN clan_members ON clan_members.user_id = cells.user_id
            AND clan_members.role != 'ex'
        LEFT JOIN clans ON clans.id = clan_members.clan_id
        WHERE cells.build_type IS NOT NULL
            AND cells.build_timer IS NULL
            AND cells.user_id IS NOT NULL
            AND cells.user_id != -1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/grid/build/factory.lua] Не удалось подготовить запрос. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    local rows = {}

    for row in stmt:nrows() do
        rows[#rows + 1] = row
    end

    local cells = {}
    local user_set = {}
    local users = {}
    local states = {}

    for i = 1, #rows do
        local row = rows[i]
        local x = row.x
        local y = row.y
        local user_id = row.user_id
        local build_type = row.build_type
        local build_level = row.build_level
        local resources = type(build_type) == "number" and build_factory[build_type] or nil

        if type(x) ~= "number" or x % 1 ~= 0
            or type(y) ~= "number" or y % 1 ~= 0 then
            logs:write("warning", string.format(
                "[services/grid/build/factory.lua] Некорректные координаты клетки. x: %s, y: %s",
                    tostring(x), tostring(y)))
        elseif type(user_id) ~= "number" or user_id % 1 ~= 0 then
            logs:write("warning", string.format(
                "[services/grid/build/factory.lua] Некорректный id владельца клетки. x: %s, y: %s, user_id: %s",
                    tostring(x), tostring(y), tostring(user_id)))
        elseif type(resources) == "table" then
            if type(build_level) ~= "number" or build_level % 1 ~= 0 or build_level < 1 then
                logs:write("warning", string.format(
                    "[services/grid/build/factory.lua] Некорректный уровень здания. x: %s, y: %s, build_level: %s",
                        tostring(x), tostring(y), tostring(build_level)))
            else
                local mined_total = 0
                local premium_percent = 0
                local premium, premium_err = premium_active(row.user_is_premium == 1, row.user_premium_until)

                if premium == nil then
                    logs:write("warning", string.format(
                        "[services/grid/build/factory.lua] Не удалось определить статус премиума. x: %d, y: %d, user_id: %d, ошибка: %s",
                            x, y, user_id, tostring(premium_err)))
                elseif premium then
                    premium_percent = premium_constants.resources_percent
                end

                for resource_id, amounts in pairs(resources) do
                    if mine_resource(states, row, x, y, user_id, build_level, resource_id, amounts, premium_percent) then
                        mined_total = mined_total + 1
                    end
                end

                if mined_total > 0 then
                    cells[#cells + 1] = { x = x, y = y }

                    if not user_set[user_id] then
                        user_set[user_id] = true
                        users[#users + 1] = user_id
                    end

                    local invader_id = row.invader_id

                    if type(invader_id) == "number" and not user_set[invader_id] then
                        user_set[invader_id] = true
                        users[#users + 1] = invader_id
                    end
                end
            end
        end
    end

    logs:write("info", string.format(
        "[services/grid/build/factory.lua] Добыча ресурсов завершена. клеток: %d, игроков: %d",
            #cells, #users))

    return cells, users
end

return factory