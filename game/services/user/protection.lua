-- game/services/user/protection.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local DURATION = 172800

local is_protected = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        return false
    end

    local stmt, err = sqlite:prepare(
        "SELECT 1 FROM users WHERE id = ? AND protect_until IS NOT NULL AND protect_until > ?")

    if not stmt then
        logs:write("error", string.format(
            "[services/user/protection.lua] Не удалось подготовить запрос защиты. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(user_id, os.time())
    local res = stmt:step()

    if res == sqlite.ROW then
        return true
    end

    if res == sqlite.DONE then
        return false
    end

    logs:write("error", string.format(
        "[services/user/protection.lua] Ошибка проверки защиты. user_id: %d, код: %s, ошибка: %s",
            user_id, tostring(res), tostring(sqlite:errmsg())))
    return nil, "common.execute_failed"
end

local exports = {}

exports.is_protected = is_protected
exports.duration = DURATION

return exports