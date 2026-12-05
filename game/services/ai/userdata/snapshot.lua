-- game/services/ai/userdata/snapshot.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local user_get = require("services.user.get")
local premium_active = require("services.premium.active")
local ai_userdata_load_clan = require("services.ai.userdata.load_clan")
local ai_userdata_load_quests = require("services.ai.userdata.load_quests")
local ai_userdata_load_market = require("services.ai.userdata.load_market")

local snapshot = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/ai/userdata/snapshot.lua] Некорректный id игрока. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "ai.userdata_failed"
    end

    local user, err = user_get(user_id)
    if not user or type(user) ~= "table" then
        logs:write("error",
            string.format("[services/ai/userdata/snapshot.lua] Не удалось получить данные игрока. User_ID: %d, Ошибка: %s",
                user_id, tostring(err)))
        return nil, err or "ai.userdata_failed"
    end

    local clan, clan_err = ai_userdata_load_clan(user_id)
    if clan_err then
        logs:write("error",
            string.format("[services/ai/userdata/snapshot.lua] Не удалось загрузить клан игрока. User_ID: %d, Ошибка: %s",
                user_id, tostring(clan_err)))
    end

    local quests, quests_err = ai_userdata_load_quests(user_id)
    if quests_err then
        logs:write("error",
            string.format("[services/ai/userdata/snapshot.lua] Не удалось загрузить квесты игрока. User_ID: %d, Ошибка: %s",
                user_id, tostring(quests_err)))
    end

    local market, market_err = ai_userdata_load_market(user_id)
    if market_err then
        logs:write("error",
            string.format("[services/ai/userdata/snapshot.lua] Не удалось загрузить лоты рынка игрока. User_ID: %d, Ошибка: %s",
                user_id, tostring(market_err)))
    end

    local premium, premium_err = premium_active(user.is_premium == 1, user.premium_until)

    if premium == nil then
        logs:write("warning",
            string.format("[services/ai/userdata/snapshot.lua] Не удалось определить статус премиума. User_ID: %d, Ошибка: %s",
                user_id, tostring(premium_err)))
        premium = false
    end

    local data = {
        id = user.id,
        username = user.username,
        premium = premium,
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
        clan = clan,
        quests = quests,
        market = market
    }

    local ok, encoded = pcall(cjson.encode, data)
    if not ok or type(encoded) ~= "string" then
        logs:write("error",
            string.format("[services/ai/userdata/snapshot.lua] Не удалось закодировать данные игрока. User_ID: %d, Ошибка: %s",
                user_id, tostring(encoded)))
        return nil, "ai.userdata_failed"
    end

    logs:write("info",
        string.format("[services/ai/userdata/snapshot.lua] Сформирован снимок данных игрока. User_ID: %d, Bytes: %d",
            user_id, #encoded))

    return encoded
end

return snapshot