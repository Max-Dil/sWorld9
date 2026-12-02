-- game/services/bots/context/load_self.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local bots_sanitize = require("services.bots.sanitize")
local bots_context_constants = require("services.bots.context.constants")

local load_self = function (user, clan_id)
    if type(user) ~= "table" or type(user.id) ~= "number" or user.id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/context/load_self.lua] Некорректные данные пользователя. Тип: %s",
                type(user)))
        return nil, "bots.user_invalid"
    end

    if clan_id ~= nil and (type(clan_id) ~= "number" or clan_id % 1 ~= 0) then
        logs:write("warning",
            string.format("[services/bots/context/load_self.lua] Некорректный id клана. Clan_ID: %s, Тип: %s",
                tostring(clan_id), type(clan_id)))
        return nil, "bots.clan_id_invalid"
    end

    local self_data = {
        my_id = user.id,
        my_name = bots_sanitize(user.username),
        capital = { user.capital_X, user.capital_Y },
        money = user.money,
        money_cap = user.limit_money,
        energy = user.energy,
        wood = user.wood,
        stone = user.stone,
        iron = user.iron,
        gold = user.gold,
        storage_cap = user.limit_resources,
        cell_price = type(user.creation_cost) == "number" and user.creation_cost or 1,
        military_used = user.military,
        military_cap = user.limit_military,
        squads = { used = user.count_squads, cap = user.limit_squads },
        units = {
            unit = user.count_unit,
            tank = user.count_tank,
            artillery = user.count_artillery,
            nuclear_artillery = user.count_nuclear_artillery
        },
        buildings = {
            logger = user.count_build_logger,
            quarry = user.count_build_quarry,
            metallurgical = user.count_build_metallurgical,
            gold = user.count_build_gold,
            bank = user.count_build_bank,
            warehouse = user.count_build_warehouse,
            housing = user.count_build_housing,
            fortress = user.count_build_fortress,
            barracks = user.count_build_barracks,
            tank = user.count_build_tank,
            gunner = user.count_build_gunner
        },
        cells = user.count_cells,
        captured = user.captured_territories,
        value = user.value,
        state_prices = bots_context_constants.state_prices
    }

    if clan_id ~= nil then
        local stmt, err = sqlite:prepare([[
            SELECT c.name, c.bank, cm.role, cm.contribution
            FROM clans c
            LEFT JOIN clan_members cm ON cm.clan_id = c.id AND cm.user_id = ?
            WHERE c.id = ?
            LIMIT 1
        ]])

        if stmt then
            stmt:bind_values(user.id, clan_id)

            if stmt:step() == sqlite.ROW then
                self_data.clan = {
                    id = clan_id,
                    name = bots_sanitize(stmt:get_value(0)),
                    bank = stmt:get_value(1),
                    my_role = stmt:get_value(2) or "member",
                    my_contribution = stmt:get_value(3) or 0
                }
            end
        else
            logs:write("error",
                string.format("[services/bots/context/load_self.lua] Не удалось подготовить запрос клана. User_ID: %d, Clan_ID: %d, Ошибка: %s",
                    user.id, clan_id, tostring(err or sqlite:errmsg())))
        end
    end

    return self_data
end

return load_self