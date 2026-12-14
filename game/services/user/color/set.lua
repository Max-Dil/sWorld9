-- game/services/user/color/set.lua
local logs = require("luhtp.logs")
local hex_color = require("libs.hex_color")
local user_set_key = require("services.user.set_key")
local user_get_key = require("services.user.get_key")
local user_pay = require("services.user.pay")
local user_is_premium = require("services.user.is_premium")
local color_constants = require("services.user.color.constants")

local set = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/user/color/set.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    local premium, premium_err = user_is_premium(user_id)

    if premium == nil then
        logs:write("error",
            string.format("[services/user/color/set.lua] Не удалось проверить премиум. user_id: %d, ошибка: %s",
                user_id, tostring(premium_err)))
        return nil, premium_err or "common.execute_failed"
    end

    if not premium then
        logs:write("warning",
            string.format("[services/user/color/set.lua] Смена цвета недоступна без премиума. user_id: %d",
                user_id))
        return nil, "user.color_premium_required"
    end

    local current, current_err = user_get_key(user_id, "color")

    if current == nil and current_err ~= nil then
        logs:write("error",
            string.format("[services/user/color/set.lua] Не удалось получить текущий цвет. user_id: %d, ошибка: %s",
                user_id, tostring(current_err)))
        return nil, current_err
    end

    local normalized = hex_color()

    if normalized == current then
        normalized = hex_color()
    end

    local paid, paid_err = user_pay(user_id, nil, color_constants.cost)

    if not paid then
        logs:write("warning",
            string.format("[services/user/color/set.lua] Не удалось оплатить смену цвета. user_id: %d, стоимость: %d, ошибка: %s",
                user_id, color_constants.cost, tostring(paid_err)))
        return nil, paid_err or "common.deduct_failed"
    end

    local updated, update_err = user_set_key(user_id, "color = ?", normalized)

    if not updated then
        logs:write("error",
            string.format("[services/user/color/set.lua] Не удалось сохранить цвет. user_id: %d, цвет: %s, ошибка: %s",
                user_id, normalized, tostring(update_err)))
        return nil, update_err or "user.update_failed"
    end

    logs:write("info",
        string.format("[services/user/color/set.lua] Цвет игрока изменён. user_id: %d, цвет: %s",
            user_id, normalized))

    return normalized
end

return set