-- game/services/clans/purge_units.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local unit_remove = require("services.grid.unit.remove")

local purge_units = function (user_id, clan_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id == 0
        or type(clan_id) ~= "number" or clan_id % 1 ~= 0 or clan_id < 1 then
        logs:write("warning", string.format(
            "[services/clans/purge_units.lua] Некорректные аргументы. user_id: %s, clan_id: %s",
                tostring(user_id), tostring(clan_id)))
        return nil, "clans.purge_failed"
    end

    local stmt, err = sqlite:prepare([[
        SELECT x, y, army_id
        FROM cells
        WHERE (
                army_id = ?
                    AND (user_id IS NULL OR user_id != ?)
                    AND (
                        EXISTS (
                            SELECT 1 FROM clan_members cmo
                            WHERE cmo.clan_id = ? AND cmo.role != 'ex' AND cmo.user_id = cells.user_id
                        )
                        OR EXISTS (
                            SELECT 1 FROM clan_members cmi
                            WHERE cmi.clan_id = ? AND cmi.role != 'ex' AND cmi.user_id = cells.invader_id
                                AND cells.invader_id != ?
                        )
                    )
            )
            OR (
                (user_id = ? OR invader_id = ?)
                    AND army_id IS NOT NULL AND army_id != ?
                    AND EXISTS (
                        SELECT 1 FROM clan_members cma
                        WHERE cma.clan_id = ? AND cma.role != 'ex' AND cma.user_id = cells.army_id
                    )
            )
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/clans/purge_units.lua] Не удалось подготовить запрос армий. user_id: %d, clan_id: %d, ошибка: %s",
                user_id, clan_id, tostring(err or sqlite:errmsg())))
        return nil, "clans.purge_failed"
    end

    stmt:bind_values(user_id, user_id, clan_id, clan_id, user_id, user_id, user_id, user_id, clan_id)

    local cells = {}

    for row in stmt:nrows() do
        if type(row.x) == "number" and row.x % 1 == 0
            and type(row.y) == "number" and row.y % 1 == 0 then
            cells[#cells + 1] = row
        else
            logs:write("warning", string.format(
                "[services/clans/purge_units.lua] Некорректные координаты клетки. user_id: %d, x: %s, y: %s",
                    user_id, tostring(row.x), tostring(row.y)))
        end
    end

    for i = 1, #cells do
        local ok, rm_err = unit_remove(cells[i].x, cells[i].y)

        if not ok then
            logs:write("error", string.format(
                "[services/clans/purge_units.lua] Не удалось удалить армию. user_id: %d, clan_id: %d, x: %d, y: %d, код: %s",
                    user_id, clan_id, cells[i].x, cells[i].y, tostring(rm_err)))
        end
    end

    return cells
end

return purge_units