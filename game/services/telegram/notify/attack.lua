-- game/services/telegram/notify/attack.lua
local logs = require("luhtp.logs")
local send_to_user = require("services.telegram.send_to_user")
local text_attack = require("services.telegram.text.attack")

local attack = function (defender_id, attacker_name, x, y)
    if type(defender_id) ~= "number" or defender_id % 1 ~= 0 or defender_id == 0 then
        logs:write("warning",
            string.format("[services/telegram/notify/attack.lua] Некорректный defender_id. defender_id: %s, тип: %s",
                tostring(defender_id), type(defender_id)))
        return nil, "user.id_invalid"
    end

    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/telegram/notify/attack.lua] Некорректная позиция x. defender_id: %d, X: %s, тип: %s",
                defender_id, tostring(x), type(x)))
        return nil, "common.x_invalid"
    end

    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/telegram/notify/attack.lua] Некорректная позиция y. defender_id: %d, Y: %s, тип: %s",
                defender_id, tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    if type(attacker_name) ~= "string" or attacker_name == "" then
        attacker_name = "unknown"
    end

    local ok, err = send_to_user(defender_id, text_attack(attacker_name, x, y))

    if ok == nil then
        logs:write("error",
            string.format("[services/telegram/notify/attack.lua] Не удалось отправить уведомление об атаке. defender_id: %d, ошибка: %s",
                defender_id, tostring(err)))
        return nil, err
    end

    return ok
end

return attack