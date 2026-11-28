-- game/services/ai/userdata.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local sqlite = require("db.sqlite.sqlite")
local user_get = require("services.user.get")
local quest_defs = require("states.quests.defs")
local resource_id_type = require("states.resource.id_type")

local load_clan = function (user_id)
    local stmt, err = sqlite:prepare([[
        SELECT c.name, cm.role, cm.contribution
        FROM clan_members cm
        JOIN clans c ON c.id = cm.clan_id
        WHERE cm.user_id = ? AND cm.role != 'ex'
        LIMIT 1
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/ai/userdata.lua] Не удалось подготовить запрос клана. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil
    end

    stmt:bind_values(user_id)

    for row in stmt:nrows() do
        if type(row.name) == "string" and type(row.contribution) == "number" then
            return row
        end

        logs:write("warning", string.format(
            "[services/ai/userdata.lua] Некорректная запись клана. user_id: %d", user_id))
    end

    return nil
end

local load_quests = function (user_id)
    local stmt, err = sqlite:prepare([[
        SELECT quest_key, level, progress, target, done, is_daily
        FROM user_quests
        WHERE user_id = ?
        ORDER BY is_daily ASC, id ASC
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/ai/userdata.lua] Не удалось подготовить запрос квестов. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil
    end

    stmt:bind_values(user_id)

    local quests = {}

    for row in stmt:nrows() do
        if type(row.quest_key) == "string" and type(row.level) == "number"
            and type(row.target) == "number" then
            row.key = row.quest_key
            row.quest_key = nil
            row.daily = row.is_daily == 1
            row.is_daily = nil
            row.done = row.done == 1

            if type(row.progress) ~= "number" then
                row.progress = 0
            end

            local reward = quest_defs.reward(row.key, row.level, row.daily)

            if type(reward) == "table" then
                for name, amount in pairs(reward) do
                    if name ~= "energy" and (type(amount) ~= "number" or amount <= 0) then
                        reward[name] = nil
                    end
                end

                row.reward = reward
            end

            quests[#quests + 1] = row
        else
            logs:write("warning", string.format(
                "[services/ai/userdata.lua] Некорректная запись квеста. user_id: %d", user_id))
        end
    end

    return quests
end

local load_market = function (user_id)
    local stmt, err = sqlite:prepare([[
        SELECT resource_id, price, amount
        FROM market_lots
        WHERE seller_id = ?
        ORDER BY resource_id ASC, price ASC
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/ai/userdata.lua] Не удалось подготовить запрос лотов рынка. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil
    end

    stmt:bind_values(user_id)

    local lots = {}

    for row in stmt:nrows() do
        local resource = resource_id_type[row.resource_id]

        if type(row.price) == "number" and type(row.amount) == "number" and type(resource) == "string" then
            row.resource = resource
            row.resource_id = nil
            lots[#lots + 1] = row
        else
            logs:write("warning", string.format(
                "[services/ai/userdata.lua] Некорректный лот рынка. user_id: %d", user_id))
        end
    end

    return lots
end

local snapshot = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/ai/userdata.lua] Некорректный id игрока. user_id: %s", tostring(user_id)))
        return nil, "ai.userdata_failed"
    end

    local user, err = user_get(user_id)

    if not user or type(user) ~= "table" then
        logs:write("error", string.format(
            "[services/ai/userdata.lua] Не удалось получить данные игрока. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, err or "ai.userdata_failed"
    end

    local data = {
        id = user.id,
        username = user.username,
        premium = user.is_premium == 1,
        tutorial = user.tutorial,
        money = user.money,
        limit_money = user.limit_money,
        energy = user.energy,
        wood = user.wood,
        stone = user.stone,
        iron = user.iron,
        gold = user.gold,
        limit_resources = user.limit_resources,
        cells = user.count_cells,
        captured = user.captured_territories,
        unit = user.count_unit,
        tank = user.count_tank,
        artillery = user.count_artillery,
        nuclear_artillery = user.count_nuclear_artillery,
        builds = {
            capital = user.count_build_capital,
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
        value = user.value,
        clan = load_clan(user_id),
        quests = load_quests(user_id),
        market = load_market(user_id)
    }

    local ok, encoded = pcall(cjson.encode, data)

    if not ok or type(encoded) ~= "string" then
        logs:write("error", string.format(
            "[services/ai/userdata.lua] Не удалось закодировать данные игрока. user_id: %d, ошибка: %s",
                user_id, tostring(encoded)))
        return nil, "ai.userdata_failed"
    end

    return encoded
end

return snapshot