-- game/services/bots/context/load_clans.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local bots_sanitize = require("services.bots.sanitize")

local load_clans = function (limit)
    if type(limit) ~= "number" or limit % 1 ~= 0 or limit < 0 then
        logs:write("warning",
            string.format("[services/bots/context/load_clans.lua] Некорректный лимит кланов. Limit: %s, Тип: %s",
                tostring(limit), type(limit)))
        return nil, "bots.limit_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT c.id, c.name, COUNT(cm.user_id) AS members, c.bank
        FROM clans c
        LEFT JOIN clan_members cm ON cm.clan_id = c.id AND cm.role != 'ex'
        GROUP BY c.id
        ORDER BY c.bank DESC
        LIMIT ?
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/bots/context/load_clans.lua] Не удалось подготовить запрос списка кланов. Ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(limit)

    local clans = {}

    for row in stmt:nrows() do
        clans[#clans + 1] = {
            id = row.id,
            name = bots_sanitize(row.name),
            members = row.members,
            bank = row.bank
        }
    end

    return clans
end

return load_clans