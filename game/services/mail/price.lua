-- game/services/mail/price.lua
local logs = require("luhtp.logs")
local config = require("libs.config")
local sqlite = require("db.sqlite.sqlite")

local DEFAULT_COST_PER_CELL = 0.1
local DEFAULT_MIN_PRICE = 1

local get_capital = function (user_id)
    local stmt, err = sqlite:prepare(
        "SELECT capital_X, capital_Y FROM users WHERE id = ?")

    if not stmt then
        logs:write("error", string.format(
            "[services/mail/price.lua] Не удалось подготовить запрос столицы. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, nil, "mail.price_failed"
    end

    stmt:bind_values(user_id)
    local res = stmt:step()

    if res == sqlite.ROW then
        return stmt:get_value(0), stmt:get_value(1)
    elseif res == sqlite.DONE then
        return nil, nil, "mail.price_failed"
    else
        logs:write("error", string.format(
            "[services/mail/price.lua] Ошибка чтения столицы. user_id: %d, код: %s, ошибка: %s",
                user_id, tostring(res), tostring(sqlite:errmsg())))
        return nil, nil, "mail.price_failed"
    end
end

local price = function (user_id, target_user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or type(target_user_id) ~= "number" or target_user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/mail/price.lua] Некорректные id для расчёта цены. user_id: %s, target_user_id: %s",
                tostring(user_id), tostring(target_user_id)))
        return nil, "mail.price_failed"
    end

    if user_id == target_user_id then
        logs:write("warning", string.format(
            "[services/mail/price.lua] Расчёт цены для самого себя. user_id: %d", user_id))
        return nil, "mail.self_send"
    end

    local ax, ay, aerr = get_capital(user_id)

    if aerr then
        return nil, aerr
    end

    local bx, by, berr = get_capital(target_user_id)

    if berr then
        return nil, berr
    end

    if type(ax) ~= "number" or type(ay) ~= "number" then
        logs:write("warning", string.format(
            "[services/mail/price.lua] У отправителя нет столицы. user_id: %d", user_id))
        return nil, "mail.capital_required"
    end

    if type(bx) ~= "number" or type(by) ~= "number" then
        logs:write("warning", string.format(
            "[services/mail/price.lua] У получателя нет столицы. user_id: %d", target_user_id))
        return nil, "mail.capital_required"
    end

    local dist = math.max(math.abs(ax - bx), math.abs(ay - by))

    local cost_per_cell = config.get_number("MAIL_COST_PER_CELL") or DEFAULT_COST_PER_CELL
    local min_price = config.get_number("MAIL_MIN_PRICE") or DEFAULT_MIN_PRICE

    if type(cost_per_cell) ~= "number" or cost_per_cell <= 0 then
        cost_per_cell = DEFAULT_COST_PER_CELL
    end

    if type(min_price) ~= "number" or min_price < 1 or min_price % 1 ~= 0 then
        min_price = DEFAULT_MIN_PRICE
    end

    local cost = math.floor(math.max(min_price, math.ceil(dist * cost_per_cell)))

    logs:write("info", string.format(
        "[services/mail/price.lua] Цена рассчитана. user_id: %d, target_user_id: %d, dist: %d, cost: %d",
            user_id, target_user_id, dist, cost))

    return cost
end

return price