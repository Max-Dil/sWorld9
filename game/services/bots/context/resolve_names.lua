-- game/services/bots/context/resolve_names.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local bots_sanitize = require("services.bots.sanitize")
local bots_context_constants = require("services.bots.context.constants")

local resolve_names = function (players, player_ids)
    if type(players) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/context/resolve_names.lua] Таблица players некорректна. Тип: %s",
                type(players)))
        return nil, "bots.players_invalid"
    end

    if type(player_ids) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/context/resolve_names.lua] Таблица player_ids некорректна. Тип: %s",
                type(player_ids)))
        return nil, "bots.player_ids_invalid"
    end

    local total = #player_ids

    if total == 0 then
        return true
    end

    local chunk_size = bots_context_constants.resolve_chunk_size

    for i = 1, total, chunk_size do
        local stop = i + chunk_size - 1

        if stop > total then
            stop = total
        end

        local chunk_len = stop - i + 1
        local sql = "SELECT id, username FROM users WHERE id IN (" .. string.rep("?,", chunk_len - 1) .. "?)"
        local stmt, err = sqlite:prepare(sql)

        if not stmt then
            logs:write("error",
                string.format("[services/bots/context/resolve_names.lua] Не удалось подготовить запрос имён игроков. Ошибка: %s",
                    tostring(err or sqlite:errmsg())))
            return nil, "common.prepare_failed"
        end

        stmt:bind_values(table.unpack(player_ids, i, stop))

        for row in stmt:nrows() do
            if type(row.username) == "string" and row.username ~= "" then
                players[tostring(row.id)] = bots_sanitize(row.username)
            end
        end
    end

    return true
end

return resolve_names