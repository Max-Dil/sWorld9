-- game/services/grid/build/locks.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local locks = function ()
    local stmt, err = sqlite:prepare("SELECT x, y, build_timer FROM cells WHERE build_timer IS NOT NULL")
    if not stmt then
        logs:write("error", string.format(
            "[services/grid/build/locks.lua] Не удалось подготовить запрос. ошибка: %s",
                tostring(err)))
        return nil, "common.prepare_failed"
    end

    local result = {}

    for row in stmt:nrows() do
        result[#result+1] = row
    end

    return result
end

return locks