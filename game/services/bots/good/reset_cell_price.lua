-- game/services/bots/good/reset_cell_price.lua
local logs = require("luhtp.logs")
local user_get_key = require("services.user.get_key")
local user_set_key = require("services.user.set_key")
local good_constants = require("services.bots.good.constants")
local good_user_bot_id = require("services.bots.good.user_bot_id")
local good_log_action = require("services.bots.good.log_action")

local reset_cell_price = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/good/reset_cell_price.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return false, "bots.id_invalid"
    end

    local bot_id, bot_err = good_user_bot_id(user_id)

    if not bot_id then
        logs:write("error",
            string.format("[services/bots/good/reset_cell_price.lua] Действие читерского инструмента без бота отклонено. user_id: %d, ошибка: %s",
                user_id, tostring(bot_err)))
        return false, bot_err or "bots.not_found"
    end

    local prev, prev_err = user_get_key(user_id, "creation_cost")

    if prev == nil then
        logs:write("error",
            string.format("[services/bots/good/reset_cell_price.lua] Не удалось прочитать цену клетки бота. user_id: %d, ошибка: %s",
                user_id, tostring(prev_err)))
        return false, prev_err or "common.player_not_found"
    end

    local updated, set_err = user_set_key(user_id, "creation_cost = ?", good_constants.default_cell_price)

    if not updated then
        logs:write("error",
            string.format("[services/bots/good/reset_cell_price.lua] Не удалось сбросить цену клетки бота. user_id: %d, ошибка: %s",
                user_id, tostring(set_err)))
        return false, set_err or "bots.good_failed"
    end

    local logged, log_err = good_log_action(bot_id, "reset_cell_price", { prev = prev })

    if not logged then
        logs:write("warning",
            string.format("[services/bots/good/reset_cell_price.lua] Не удалось записать действие в лог бота. user_id: %d, bot_id: %d, ошибка: %s",
                user_id, bot_id, tostring(log_err)))
    end

    logs:write("info",
        string.format("[services/bots/good/reset_cell_price.lua] Сброшена цена клетки бота. user_id: %d, bot_id: %d, prev: %s",
            user_id, bot_id, tostring(prev)))

    return true
end

return reset_cell_price