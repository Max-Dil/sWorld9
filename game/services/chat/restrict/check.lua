-- game/services/chat/restrict/check.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local check = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/chat/restrict/check.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT kind, until
        FROM chat_restrictions
        WHERE user_id = ?
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/chat/restrict/check.lua] Не удалось подготовить запрос. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "chat.restrict_failed"
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res == sqlite.DONE then
        return nil
    elseif res ~= sqlite.ROW then
        logs:write("error", string.format(
            "[services/chat/restrict/check.lua] Ошибка чтения ограничения. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, "chat.restrict_failed"
    end

    local kind = stmt:get_value(0)
    local until_time = stmt:get_value(1)

    if type(kind) ~= "string" or type(until_time) ~= "number" then
        return nil
    end

    if until_time <= os.time() then
        return nil
    end

    return kind, until_time
end

return check
