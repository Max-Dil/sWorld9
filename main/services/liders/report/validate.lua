-- main/services/liders/report/validate.lua
local logs = require("luhtp.logs")
local constants = require("services.liders.report.constants")
local is_id = require("services.liders.report.is_id")
local is_count = require("services.liders.report.is_count")

local validate = function (server_id, players)
    if not is_id(server_id) then
        logs:write("warning",
            string.format("[main/services/liders/report/validate.lua] Не валидный server_id. тип: %s",
                type(server_id)))
        return "liders.server_id_invalid"
    end

    if type(players) ~= "table" or #players < 1 or #players > constants.MAX_PLAYERS then
        logs:write("warning",
            string.format("[main/services/liders/report/validate.lua] Не валидный список игроков. размер: %s",
                tostring(type(players) == "table" and #players or "not_array")))
        return "liders.players_invalid"
    end

    for i = 1, #players do
        local player = players[i]

        if type(player) ~= "table" then
            logs:write("warning",
                string.format("[main/services/liders/report/validate.lua] Игрок не является объектом. индекс: %d",
                    i))
            return "liders.player_invalid"
        end

        if not is_id(player.player_id)
            or not is_count(player.value)
            or not is_count(player.captured_territories)
            or type(player.updated_at) ~= "string"
            or #player.updated_at ~= 20
            or not player.updated_at:match(constants.ISO_PATTERN) then
            logs:write("warning",
                string.format("[main/services/liders/report/validate.lua] Не валидные данные игрока. индекс: %d, player_id: %s",
                    i, tostring(player.player_id)))
            return "liders.player_invalid"
        end
    end

    return nil
end

return validate