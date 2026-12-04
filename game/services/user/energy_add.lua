-- game/services/user/energy_add.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local user_set_key = require("services.user.set_key")
local build_energy = require("states.build.energy")
local build_type_id = require("states.build.type_id")

local energy_limit = 72
local max_capital_level = 5
local cell_price_decay = 0.9
local cell_price_min = 1.0

local amounts = build_energy[build_type_id.capital]

local decay_cell_price = function ()
    local step, err = sqlite:execute([[
        UPDATE users
        SET creation_cost = MAX(?, creation_cost * ?)
        WHERE creation_cost > ?
    ]], cell_price_min, cell_price_decay, cell_price_min)

    if not step then
        logs:write("error", string.format(
            "[services/user/energy_add.lua] Не удалось снизить цену клетки. код: %s",
                tostring(err)))
        return 0
    end

    return sqlite:changes()
end

local energy_add = function ()
    local decayed = decay_cell_price()

    if type(amounts) ~= "table" then
        logs:write("error",
            string.format("[services/user/energy_add.lua] В states/build/energy.lua нет значений для Мэрии"))
        return nil, "common.states_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT
            users.id,
            users.energy,
            cells.build_level,
            cells.build_timer
        FROM users
        LEFT JOIN cells ON cells.x = users.capital_X AND cells.y = users.capital_Y
        WHERE users.capital_X IS NOT NULL
            AND users.capital_Y IS NOT NULL
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/user/energy_add.lua] Не удалось подготовить запрос. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    local rows = {}

    for row in stmt:nrows() do
        rows[#rows + 1] = row
    end

    local users = {}

    for i = 1, #rows do
        local row = rows[i]
        local user_id = row.id
        local energy = row.energy
        local build_level = row.build_level

        if type(user_id) ~= "number" or user_id % 1 ~= 0 then
            logs:write("warning", string.format(
                "[services/user/energy_add.lua] Некорректный id игрока. user_id: %s, тип: %s",
                    tostring(user_id), type(user_id)))
        else
            local paid, paid_err = user_set_key(user_id, "money = money + 1")

            if not paid then
                logs:write("error", string.format(
                    "[services/user/energy_add.lua] Не удалось начислить монету. user_id: %d, код: %s",
                        user_id, tostring(paid_err)))
            end

            if row.build_timer == nil then
                if type(energy) ~= "number" or energy < 0 or energy % 1 ~= 0 then
                    logs:write("warning", string.format(
                        "[services/user/energy_add.lua] Некорректное значение энергии. user_id: %s, energy: %s",
                            tostring(user_id), tostring(energy)))
                elseif type(build_level) ~= "number" or build_level % 1 ~= 0
                    or build_level < 1 or build_level > max_capital_level then
                    logs:write("warning", string.format(
                        "[services/user/energy_add.lua] Некорректный уровень Мэрии. user_id: %s, build_level: %s",
                            tostring(user_id), tostring(build_level)))
                elseif type(amounts[build_level]) ~= "number" or amounts[build_level] < 1 then
                    logs:write("warning", string.format(
                        "[services/user/energy_add.lua] Нет значения энергии для уровня Мэрии. user_id: %s, build_level: %d",
                            user_id, build_level))
                elseif energy < energy_limit then
                    local amount = amounts[build_level]
                    local updated, set_err = user_set_key(user_id,
                        "energy = CASE WHEN energy + ? > ? THEN ? ELSE energy + ? END",
                        { amount, energy_limit, energy_limit, amount })

                    if not updated then
                        logs:write("error", string.format(
                            "[services/user/energy_add.lua] Не удалось начислить энергию. user_id: %d, amount: %d, код: %s",
                                user_id, amount, tostring(set_err)))
                    end
                end
            end

            users[#users + 1] = user_id
        end
    end

    logs:write("info", string.format(
        "[services/user/energy_add.lua] Начисление энергии и монет завершено. игроков: %d, лимит энергии: %d, цена клетки снижена у: %d",
            #users, energy_limit, decayed))

    return users
end

return energy_add