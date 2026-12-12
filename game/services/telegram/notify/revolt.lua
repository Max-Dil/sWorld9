-- game/services/telegram/notify/revolt.lua
local logs = require("luhtp.logs")
local send_to_user = require("services.telegram.send_to_user")
local text_revolt = require("services.telegram.text.revolt")

local revolt = function (lord_id, vassal_name, x, y)
    if type(lord_id) ~= "number" or lord_id % 1 ~= 0 or lord_id == 0 then
        logs:write("warning",
            string.format("[services/telegram/notify/revolt.lua] Некорректный lord_id. lord_id: %s, тип: %s",
                tostring(lord_id), type(lord_id)))
        return nil, "user.id_invalid"
    end

    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/telegram/notify/revolt.lua] Некорректная позиция x. lord_id: %d, X: %s, тип: %s",
                lord_id, tostring(x), type(x)))
        return nil, "common.x_invalid"
    end

    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/telegram/notify/revolt.lua] Некорректная позиция y. lord_id: %d, Y: %s, тип: %s",
                lord_id, tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    if type(vassal_name) ~= "string" or vassal_name == "" then
        vassal_name = "unknown"
    end

    local ok, err = send_to_user(lord_id, text_revolt(vassal_name, x, y))

    if ok == nil then
        logs:write("error",
            string.format("[services/telegram/notify/revolt.lua] Не удалось отправить уведомление о восстании. lord_id: %d, ошибка: %s",
                lord_id, tostring(err)))
        return nil, err
    end

    return ok
end

return revolt