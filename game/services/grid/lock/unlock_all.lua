-- game/services/grid/lock/unlock_all.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local unlock_all = function ()
    local res = sqlite:execute([[
        UPDATE cells
        SET is_active = 1;
    ]])

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/grid/lock/unlock_all.lua] Ошибка выполнения запроса. Код: %s, ошибка: %s",
                tostring(res), tostring(sqlite:errmsg())))
        return nil, "Ошибка выполнения запроса"
    end

    logs:write("info", "[services/grid/lock/unlock_all.lua] Все клетки разблокированы.")

    return true
end

return unlock_all