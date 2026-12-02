-- game/services/bots/store/alloc_user_id.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local bots_config = require("services.bots.config")

local alloc_user_id = function ()
    local base = bots_config.id_base()

    if type(base) ~= "number" or base % 1 ~= 0 then
        logs:write("error",
            string.format("[services/bots/store/alloc_user_id.lua] Некорректный базовый id бота из конфигурации. Base: %s, Тип: %s",
                tostring(base), type(base)))
        return nil, "bots.config_invalid"
    end

    local stmt, err = sqlite:prepare("SELECT MIN(user_id) FROM bots")

    if not stmt then
        logs:write("error",
            string.format("[services/bots/store/alloc_user_id.lua] Не удалось подготовить запрос минимума id. Ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    local res = stmt:step()

    if res ~= sqlite.ROW then
        logs:write("error",
            string.format("[services/bots/store/alloc_user_id.lua] Ошибка чтения минимального id бота. Код: %s, Ошибка: %s",
                tostring(res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    local min_id = stmt:get_value(0)

    if type(min_id) ~= "number" or min_id > base then
        return base
    end

    return min_id - 1
end

return alloc_user_id