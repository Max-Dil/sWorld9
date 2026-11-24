-- game/services/clans/list.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local bonus = require("services.clans.bonus")

local list = function (query)
    if query ~= nil then
        if type(query) ~= "string" then
            logs:write("warning", string.format(
                "[services/clans/list.lua] Некорректный поисковый запрос. query: %s, тип: %s",
                    tostring(query), type(query)))
            return nil, "clans.query_invalid"
        end

        query = query:match("^%s*(.-)%s*$")

        if query == "" then
            query = nil
        elseif #query > 64 then
            query = query:sub(1, 64)
        end
    end

    local stmt, err

    if query then
        stmt, err = sqlite:prepare([[
            SELECT
                c.id,
                c.name,
                c.color,
                c.bank,
                u.username AS leader_name,
                (
                    SELECT COUNT(*)
                    FROM clan_members cm
                    WHERE cm.clan_id = c.id AND cm.role != 'ex'
                ) AS members
            FROM clans c
            JOIN users u ON u.id = c.leader_id
            WHERE c.name LIKE ?
            ORDER BY members DESC, c.bank DESC
            LIMIT ?
        ]])
    else
        stmt, err = sqlite:prepare([[
            SELECT
                c.id,
                c.name,
                c.color,
                c.bank,
                u.username AS leader_name,
                (
                    SELECT COUNT(*)
                    FROM clan_members cm
                    WHERE cm.clan_id = c.id AND cm.role != 'ex'
                ) AS members
            FROM clans c
            JOIN users u ON u.id = c.leader_id
            ORDER BY members DESC, c.bank DESC
            LIMIT ?
        ]])
    end

    if not stmt then
        logs:write("error", string.format(
            "[services/clans/list.lua] Не удалось подготовить запрос списка кланов. ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "clans.list_failed"
    end

    if query then
        stmt:bind_values("%" .. query .. "%", 50)
    else
        stmt:bind_values(50)
    end

    local clans = {}

    for row in stmt:nrows() do
        if type(row.id) == "number" and row.id % 1 == 0
            and type(row.name) == "string"
            and type(row.color) == "string"
            and type(row.bank) == "number"
            and type(row.members) == "number" then
            local percent = bonus(row.bank)

            clans[#clans + 1] = {
                id = row.id,
                name = row.name,
                color = row.color,
                bank = row.bank,
                leader_name = type(row.leader_name) == "string" and row.leader_name or nil,
                members = row.members,
                bonus = percent
            }
        else
            logs:write("warning", string.format(
                "[services/clans/list.lua] Некорректная строка списка кланов. id: %s, name: %s",
                    tostring(row.id), tostring(row.name)))
        end
    end

    return {
        clans = clans,
        total = #clans
    } -- TODO: проверить реально ли эти данные нужны клиенту
end

return list