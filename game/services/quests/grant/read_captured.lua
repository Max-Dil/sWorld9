-- game/services/quests/grant/read_captured.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local read_captured = function (user_id)
    local stmt, err = sqlite:prepare(
        "SELECT 1 FROM cells WHERE user_id = ? AND invader_id IS NOT NULL AND invader_id != ? LIMIT 1")

    if not stmt then
        logs:write("error", string.format(
            "[services/quests/grant/read_captured.lua] Не удалось подготовить запрос захваченных клеток. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil
    end

    stmt:bind_values(user_id, user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return 1
    end

    if res == sqlite.DONE then
        return 0
    end

    logs:write("error", string.format(
        "[services/quests/grant/read_captured.lua] Ошибка чтения захваченных клеток. user_id: %d, код: %s",
            user_id, tostring(res)))

    return nil
end

return read_captured