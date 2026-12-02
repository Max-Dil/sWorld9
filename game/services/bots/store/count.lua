-- game/services/bots/store/count.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local count = function ()
    local stmt, err = sqlite:prepare("SELECT COUNT(*) FROM bots")

    if not stmt then
        logs:write("error",
            string.format("[services/bots/store/count.lua] Не удалось подготовить запрос количества ботов. Ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return 0, "common.prepare_failed"
    end

    local res = stmt:step()

    if res ~= sqlite.ROW then
        logs:write("error",
            string.format("[services/bots/store/count.lua] Ошибка подсчета количества ботов. Код: %s, Ошибка: %s",
                tostring(res), tostring(sqlite:errmsg())))
        return 0, "common.execute_failed"
    end

    local total = stmt:get_value(0)

    if type(total) ~= "number" then
        logs:write("warning",
            string.format("[services/bots/store/count.lua] Получено некорректное количество ботов. Total: %s, Тип: %s",
                tostring(total), type(total)))
        return 0
    end

    return total
end

return count