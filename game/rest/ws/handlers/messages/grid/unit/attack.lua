-- game/rest/ws/handlers/messages/grid/unit/attack.lua
local logs = require("luhtp.logs")
local unit_attack = require("services.grid.unit.attack")
local unit_id_type = require("states.unit.id_type")
local grid_get = require("services.grid.get")
local mail_attack_notify = require("services.mail.attack_notify")
local telegram_notify_attack = require("services.telegram.notify.attack")
local messages = require("rest.ws.modules.messages")
local ws_constants = require("rest.ws.modules.constants")

local notify_user = function (user_id, sent)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or sent[user_id] then
        return
    end

    sent[user_id] = true
    messages.send(user_id, ws_constants.user_get_data)
end

local notify_defender = function (attacker_id, defender_id, attacker_name, tx, ty, unit_name, mailed)
    if type(defender_id) ~= "number" or defender_id % 1 ~= 0
        or defender_id == attacker_id or mailed[defender_id] then
        return
    end

    mailed[defender_id] = true

    local ok, err = mail_attack_notify(attacker_id, defender_id, attacker_name, tx, ty, unit_name)

    if not ok then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/grid/unit/attack.lua] Не удалось отправить уведомление об атаке. attacker_id: %d, defender_id: %d, код: %s",
                attacker_id, defender_id, tostring(err)))
    end

    local telegram_ok, telegram_err = telegram_notify_attack(defender_id, attacker_name, tx, ty)

    if telegram_ok == nil then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/grid/unit/attack.lua] Не удалось отправить telegram-уведомление об атаке. attacker_id: %d, defender_id: %d, код: %s",
                attacker_id, defender_id, tostring(telegram_err)))
    end
end

local attack = function (result, data, ws)
    local user_id = ws.user_id
    local x, y, tx, ty = data.x, data.y, data.tx, data.ty

    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/unit/attack.lua] Некорректная позиция x. user_id: %s, X: %s, тип: %s",
                tostring(user_id), tostring(x), type(x)))
        result.error = "common.x_invalid"
        return
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/unit/attack.lua] Некорректная позиция y. user_id: %s, Y: %s, тип: %s",
                tostring(user_id), tostring(y), type(y)))
        result.error = "common.y_invalid"
        return
    end
    if type(tx) ~= "number" or tx % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/unit/attack.lua] Некорректная позиция tx. user_id: %s, TX: %s, тип: %s",
                tostring(user_id), tostring(tx), type(tx)))
        result.error = "common.x_invalid"
        return
    end
    if type(ty) ~= "number" or ty % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/unit/attack.lua] Некорректная позиция ty. user_id: %s, TY: %s, тип: %s",
                tostring(user_id), tostring(ty), type(ty)))
        result.error = "common.y_invalid"
        return
    end

    local ok, outcome = unit_attack(x, y, tx, ty, user_id)

    if not ok then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/unit/attack.lua] Атака не выполнена. user_id: %d, X: %d, Y: %d, TX: %d, TY: %d, ошибка: %s",
                user_id, x, y, tx, ty, tostring(outcome)))
        result.error = outcome or "unit.attack_failed"
        return
    end

    local attacker_name = unit_id_type[outcome.army_type] or "unit"

    logs:write("info",
        string.format("[rest/ws/handlers/messages/grid/unit/attack.lua] Атака выполнена. user_id: %d, X: %d, Y: %d, TX: %d, TY: %d, unit_name: %s, вид: %s",
            user_id, x, y, tx, ty, attacker_name, tostring(outcome.attack_kind)))

    if outcome.cell_removed then
        messages.send_visible("cell_remove", { x = tx, y = ty })
    else
        local target_cell, target_cell_err = grid_get(tx, ty)

        if target_cell then
            messages.send_visible("cell_update", target_cell, tx, ty)
        else
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/unit/attack.lua] Не удалось получить целевую клетку для рассылки. TX: %d, TY: %d, код: %s",
                    tx, ty, tostring(target_cell_err)))
        end
    end

    if outcome.source_cell_removed then
        messages.send_visible("cell_remove", { x = x, y = y })
    else
        local source_cell, source_cell_err = grid_get(x, y)

        if source_cell then
            messages.send_visible("cell_update", source_cell, x, y)
        else
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/unit/attack.lua] Не удалось получить исходную клетку для рассылки. X: %d, Y: %d, код: %s",
                    x, y, tostring(source_cell_err)))
        end
    end

    messages.send_visible("cell_attack", {
        x = x,
        y = y,
        tx = tx,
        ty = ty,
        unit_name = attacker_name,
    }, x, y)

    if outcome.counter and outcome.target_army_type then
        local defender_name = unit_id_type[outcome.target_army_type] or "unit"

        messages.send_visible("cell_attack", {
            x = tx,
            y = ty,
            tx = x,
            ty = y,
            unit_name = defender_name,
        }, tx, ty)
    end

    local sent = {}

    notify_user(user_id, sent)
    notify_user(outcome.target_owner_id, sent)
    notify_user(outcome.army_owner_id, sent)

    local attacker_username = type(ws.username) == "string" and ws.username or tostring(user_id)
    local unit_name = attacker_name
    local mailed = {}

    notify_defender(user_id, outcome.target_owner_id, attacker_username, tx, ty, unit_name, mailed)
    notify_defender(user_id, outcome.army_owner_id, attacker_username, tx, ty, unit_name, mailed)

    result.data = {
        captured = outcome.captured or false,
        cell_removed = outcome.cell_removed or false,
        defense = outcome.defense,
        counter_defense = outcome.counter_defense,
        plunder = outcome.plunder,
    }
end

return attack