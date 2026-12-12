-- game/services/telegram/notify/clan_kick.lua
local logs = require("luhtp.logs")
local send_to_user = require("services.telegram.send_to_user")
local text_clan_kick = require("services.telegram.text.clan_kick")

local clan_kick = function (user_id, clan_name)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id == 0 then
        logs:write("warning",
            string.format("[services/telegram/notify/clan_kick.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    if type(clan_name) ~= "string" or clan_name == "" then
        logs:write("warning",
            string.format("[services/telegram/notify/clan_kick.lua] Некорректное название клана. user_id: %d, тип: %s",
                user_id, type(clan_name)))
        return nil, "clans.name_invalid"
    end

    local ok, err = send_to_user(user_id, text_clan_kick(clan_name))

    if ok == nil then
        logs:write("error",
            string.format("[services/telegram/notify/clan_kick.lua] Не удалось отправить уведомление об изгнании. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, err
    end

    return ok
end

return clan_kick