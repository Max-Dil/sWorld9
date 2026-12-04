-- game/services/grid/build/limits/apply.lua
local logs = require("luhtp.logs")
local limit_config = require("states.build.limit")
local get_key = require("services.user.get_key")
local set_key = require("services.user.set_key")

local apply = function (scope, user_id, build_type, delta_by_limit)
    local limit_info = limit_config[build_type]

    if not limit_info then
        return true
    end

    for limit_key, delta in pairs(delta_by_limit) do
        if delta ~= 0 then
            local current, get_err = get_key(user_id, limit_key)

            if not current then
                logs:write("error",
                    string.format("[%s] Ошибка получения текущего лимита. user_id: %d, limit_key: %s, ошибка: %s",
                        scope, user_id, limit_key, tostring(get_err)))
                return nil, "Ошибка получения текущего лимита " .. limit_key
            end

            local new_value = current + delta

            if new_value < 0 then
                new_value = 0
            end

            local ok_set, set_err = set_key(user_id, limit_key .. " = ?", new_value)

            if not ok_set then
                logs:write("error",
                    string.format("[%s] Ошибка установки лимита. user_id: %d, limit_key: %s, new_value: %d, ошибка: %s",
                        scope, user_id, limit_key, new_value, tostring(set_err)))
                return nil, "Ошибка установки лимита " .. limit_key
            end
        end
    end

    return true
end

return apply