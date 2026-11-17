-- game/rest/ws/handlers/messages/grid/unit/attack.lua
local logs = require("luhtp.logs")
local unit_attack = require("services.grid.unit.attack")
local unit_id_type = require("states.unit.id_type")
local grid_get = require("services.grid.get")
local grid_get_key = require("services.grid.get_key")
local mail_attack_notify = require("services.mail.attack_notify")
local messages = require("rest.ws.modules.messages")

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

    local ok, army_type = unit_attack(x, y, tx, ty, user_id)

    if not ok then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/unit/attack.lua] Атака не выполнена. user_id: %d, X: %d, Y: %d, TX: %d, TY: %d, ошибка: %s",
                user_id, x, y, tx, ty, tostring(army_type)))
        result.error = army_type or "unit.attack_failed"
        return
    end

    local unit_name = unit_id_type[army_type] or "unit"

    logs:write("info",
        string.format("[rest/ws/handlers/messages/grid/unit/attack.lua] Атака выполнена. user_id: %d, X: %d, Y: %d, TX: %d, TY: %d, unit_name: %s",
            user_id, x, y, tx, ty, unit_name))

    messages.send_visible("cell_update", grid_get(x, y), x, y)
    messages.send_visible("cell_attack", {
        x = x,
        y = y,
        tx = tx,
        ty = ty,
        unit_name = unit_name,
    }, x, y)

    local defender_id, _ = grid_get_key(tx, ty, "user_id")

    if type(defender_id) == "number" and defender_id % 1 == 0 and defender_id ~= user_id then
        mail_attack_notify(user_id, defender_id, ws.username, tx, ty, unit_name)
    end

    result.data = { x = tx, y = ty }
end

return attack