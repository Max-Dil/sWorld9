-- game/services/bots/context/load_cells.lua
local logs = require("luhtp.logs")
local bots_context_select_cells = require("services.bots.context.select_cells")

local load_cells = function (user_id, clan_member_ids)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/context/load_cells.lua] Некорректный id игрока. User_ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "bots.user_id_invalid"
    end

    if type(clan_member_ids) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/context/load_cells.lua] Список участников клана должен быть таблицей. Тип: %s",
                type(clan_member_ids)))
        return nil, "bots.clan_members_invalid"
    end

    local own_sql = [[
        SELECT x, y, user_id, invader_id, build_type, build_level, build_timer,
            army_id, army_type, army_count, unit_timer
        FROM cells WHERE user_id = ?
    ]]

    local captured_sql = [[
        SELECT x, y, user_id, invader_id, build_type, build_level, build_timer,
            army_id, army_type, army_count, unit_timer
        FROM cells WHERE invader_id = ?
    ]]

    local own, own_err = bots_context_select_cells(own_sql, { user_id })

    if not own then
        logs:write("error",
            string.format("[services/bots/context/load_cells.lua] Не удалось загрузить свои клетки. User_ID: %d, Ошибка: %s",
                user_id, tostring(own_err)))
        return nil, own_err
    end

    local captured, captured_err = bots_context_select_cells(captured_sql, { user_id })

    if not captured then
        logs:write("error",
            string.format("[services/bots/context/load_cells.lua] Не удалось загрузить захваченные клетки. User_ID: %d, Ошибка: %s",
                user_id, tostring(captured_err)))
        return nil, captured_err
    end

    local clanmate_cells = {}
    local members_count = #clan_member_ids

    if members_count > 0 then
        local clan_sql = [[
            SELECT x, y, user_id, invader_id, build_type, build_level, build_timer,
                army_id, army_type, army_count, unit_timer
            FROM cells
            WHERE user_id IN (]] .. string.rep("?,", members_count - 1) .. [[?)
            LIMIT 150
        ]]

        local loaded, loaded_err = bots_context_select_cells(clan_sql, clan_member_ids)

        if loaded then
            clanmate_cells = loaded
        else
            logs:write("error",
                string.format("[services/bots/context/load_cells.lua] Не удалось загрузить клетки соклановцев. User_ID: %d, Ошибка: %s",
                    user_id, tostring(loaded_err)))
        end
    end

    return {
        own = own,
        captured = captured,
        clanmate_cells = clanmate_cells
    }
end

return load_cells