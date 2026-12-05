-- game/services/user/is_premium.lua
local user_get_key = require("services.user.get_key")
local premium_active = require("services.premium.active")
local logs = require("luhtp.logs")

local is_premium = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/user/is_premium.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    local values, err = user_get_key(user_id, "is_premium, premium_until", true)

    if not values then
        logs:write("error",
            string.format("[services/user/is_premium.lua] Не удалось получить статус премиума. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, err or "user.get_failed"
    end

    local flag = values[1]
    local until_at = values[2]
    local active, active_err = premium_active(flag == 1, until_at)

    if active == nil then
        logs:write("error",
            string.format("[services/user/is_premium.lua] Некорректный статус премиума в бд. user_id: %d, флаг: %s, срок: %s, ошибка: %s",
                user_id, tostring(flag), tostring(until_at), tostring(active_err)))
        return nil, active_err
    end

    return active
end

return is_premium