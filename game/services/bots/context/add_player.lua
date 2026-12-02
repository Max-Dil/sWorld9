-- game/services/bots/context/add_player.lua
local logs = require("luhtp.logs")

local add_player = function (players, player_ids, id)
    if type(players) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/context/add_player.lua] Таблица players некорректна. Тип: %s",
                type(players)))
        return nil, "bots.players_invalid"
    end

    if type(player_ids) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/context/add_player.lua] Таблица player_ids некорректна. Тип: %s",
                type(player_ids)))
        return nil, "bots.player_ids_invalid"
    end

    if type(id) ~= "number" or id % 1 ~= 0 or id == -1 then
        return false
    end

    local key = tostring(id)

    if players[key] then
        return false
    end

    players[key] = "id_" .. key
    player_ids[#player_ids + 1] = id

    return true
end

return add_player