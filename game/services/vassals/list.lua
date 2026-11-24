-- game/services/vassals/list.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local online = require("services.user.admin.online")
local user_get_key = require("services.user.get_key")

local list = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id < 1 then
        logs:write("warning", string.format(
            "[services/vassals/list.lua] Некорректный id лорда. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    local total, total_err = user_get_key(user_id, "captured_territories")

    if not total then
        logs:write("error", string.format(
            "[services/vassals/list.lua] Не удалось получить счётчик захваченных клеток лорда. user_id: %d, ошибка: %s",
                user_id, tostring(total_err)))
        return nil, total_err or "vassals.list_failed"
    end

    if type(total) ~= "number" or total < 0 or total % 1 ~= 0 then
        logs:write("error", string.format(
            "[services/vassals/list.lua] Некорректный счётчик захваченных клеток лорда. user_id: %d, captured_territories: %s",
                user_id, tostring(total)))
        return nil, "vassals.list_failed"
    end

    local stmt, err = sqlite:prepare([[
        SELECT
            cells.user_id AS vassal_id,
            users.username AS username,
            COUNT(*) AS territories,
            vassal_taxes.tax AS tax
        FROM cells
        LEFT JOIN users ON users.id = cells.user_id
        LEFT JOIN vassal_taxes ON vassal_taxes.lord_id = cells.invader_id
            AND vassal_taxes.vassal_id = cells.user_id
        WHERE cells.invader_id = ?
            AND cells.user_id IS NOT NULL
            AND cells.user_id != ?
        GROUP BY cells.user_id
        ORDER BY territories DESC, vassal_id ASC
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/vassals/list.lua] Не удалось подготовить запрос вассалов. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil, "vassals.list_failed"
    end

    stmt:bind_values(user_id, user_id)

    local vassals = {}

    for row in stmt:nrows() do
        local vassal_id = row.vassal_id
        local territories = row.territories

        if type(vassal_id) == "number" and vassal_id % 1 == 0 and vassal_id >= 1
            and type(territories) == "number" and territories > 0 then
            local tax = row.tax

            if type(tax) ~= "number" or tax % 1 ~= 0 or tax < 0 or tax > 20 then
                tax = 20
            end

            vassals[#vassals + 1] = {
                player_id = vassal_id,
                username = type(row.username) == "string" and row.username or nil,
                territories = territories,
                tax = tax,
                online = online.get_connections(vassal_id) ~= nil
            }
        else
            logs:write("warning", string.format(
                "[services/vassals/list.lua] Некорректная строка вассалов. lord_id: %d, vassal_id: %s, territories: %s",
                    user_id, tostring(vassal_id), tostring(territories)))
        end
    end

    return {
        total = total,
        players = #vassals,
        vassals = vassals
    } -- TODO: проверить что реально нужно возрщаать и нужна ли эта таблица
end

return list