-- game/services/grid/lock/lock_all.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local lock_all = function ()
    local res = sqlite:execute([[
        UPDATE cells
        SET is_active = 0;
    ]])

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/grid/lock/lock_all.lua] Ошибка выполнения запроса. Код: %s, ошибка: %s",
                tostring(res), tostring(sqlite:errmsg())))
        return nil, "Ошибка выполнения запроса"
    end

    logs:write("info", "[services/grid/lock/lock_all.lua] Все клетки заблокированы.")

    return true
end

return lock_all