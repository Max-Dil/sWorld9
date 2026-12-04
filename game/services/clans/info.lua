-- game/services/clans/info.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local bonus = require("services.clans.bonus")
local clans_progress_constants = require("services.clans.progress.constants")
local clans_progress_quest_row = require("services.clans.progress.quest_row")
local maintenance_next = require("services.clans.maintenance.next")

local info = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id == 0 then
        logs:write("warning", string.format(
            "[services/clans/info.lua] Некорректный id игрока. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_invalid"
    end

    local member_stmt, member_err = sqlite:prepare([[
        SELECT clan_id, role, contribution
        FROM clan_members
        WHERE user_id = ? AND role != 'ex'
        LIMIT 1
    ]])

    if not member_stmt then
        logs:write("error", string.format(
            "[services/clans/info.lua] Не удалось подготовить запрос членства. user_id: %d, ошибка: %s",
                user_id, tostring(member_err or sqlite:errmsg())))
        return nil, "clans.info_failed"
    end

    member_stmt:bind_values(user_id)
    local member_res = member_stmt:step()

    local clan = nil
    local members = {}

    if member_res == sqlite.ROW then
        local clan_id = member_stmt:get_value(0)
        local my_role = member_stmt:get_value(1)
        local my_contribution = member_stmt:get_value(2)

        if type(clan_id) == "number" and clan_id % 1 == 0 then
            local clan_stmt, clan_err = sqlite:prepare([[
                SELECT id, name, color, bank, chat_conversation_id, private
                FROM clans
                WHERE id = ?
                LIMIT 1
            ]])

            if not clan_stmt then
                logs:write("error", string.format(
                    "[services/clans/info.lua] Не удалось подготовить запрос клана. user_id: %d, ошибка: %s",
                        user_id, tostring(clan_err or sqlite:errmsg())))
                return nil, "clans.info_failed"
            end

            clan_stmt:bind_values(clan_id)
            local clan_res = clan_stmt:step()

            if clan_res == sqlite.ROW then
                local bank = clan_stmt:get_value(3)
                local percent, current_threshold, next_threshold = bonus(bank)

                local private = clan_stmt:get_value(5)

                clan = {
                    id = clan_stmt:get_value(0),
                    name = clan_stmt:get_value(1),
                    color = clan_stmt:get_value(2),
                    bank = bank,
                    chat_conversation_id = clan_stmt:get_value(4),
                    private = private == 1,
                    bonus = {
                        percent = percent,
                        current_threshold = current_threshold,
                        next_threshold = next_threshold
                    },
                    my_role = type(my_role) == "string" and my_role or nil,
                    my_contribution = type(my_contribution) == "number" and my_contribution or 0
                }

                local list_stmt, list_err = sqlite:prepare([[
                    SELECT
                        cm.user_id,
                        cm.role,
                        cm.contribution,
                        cm.joined_at,
                        u.username
                    FROM clan_members cm
                    JOIN users u ON u.id = cm.user_id
                    WHERE cm.clan_id = ? AND cm.role != 'ex'
                    ORDER BY cm.joined_at
                ]])

                if not list_stmt then
                    logs:write("error", string.format(
                        "[services/clans/info.lua] Не удалось подготовить запрос участников. clan_id: %d, ошибка: %s",
                            clan_id, tostring(list_err or sqlite:errmsg())))
                    return nil, "clans.info_failed"
                end

                list_stmt:bind_values(clan_id)

                for row in list_stmt:nrows() do
                    if type(row.user_id) == "number" and row.user_id % 1 == 0
                        and type(row.role) == "string" then
                        local contribution = type(row.contribution) == "number" and row.contribution or 0
                        local percent = 0

                        if clan.bank > 0 and contribution > 0 then
                            percent = math.floor(contribution * 100 / clan.bank + 0.5)
                        end

                        members[#members + 1] = {
                            user_id = row.user_id,
                            username = type(row.username) == "string" and row.username or nil,
                            role = row.role,
                            contribution = contribution,
                            percent = percent,
                            joined_at = type(row.joined_at) == "number" and row.joined_at or 0
                        }
                    else
                        logs:write("warning", string.format(
                            "[services/clans/info.lua] Некорректная строка участника. clan_id: %d, user_id: %s",
                                clan_id, tostring(row.user_id)))
                    end
                end
            elseif clan_res ~= sqlite.DONE then
                logs:write("error", string.format(
                    "[services/clans/info.lua] Ошибка чтения клана. clan_id: %d, код: %s",
                        clan_id, tostring(clan_res)))
                return nil, "clans.info_failed"
            end
        end
    elseif member_res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/clans/info.lua] Ошибка чтения членства. user_id: %d, код: %s",
                user_id, tostring(member_res)))
        return nil, "clans.info_failed"
    end

    local deposits = {}

    local ex_stmt, ex_err = sqlite:prepare([[
        SELECT
            cm.clan_id,
            cm.contribution,
            c.name AS clan_name
        FROM clan_members cm
        JOIN clans c ON c.id = cm.clan_id
        WHERE cm.user_id = ? AND cm.role = 'ex'
    ]])

    if not ex_stmt then
        logs:write("error", string.format(
            "[services/clans/info.lua] Не удалось подготовить запрос вкладов. user_id: %d, ошибка: %s",
                user_id, tostring(ex_err or sqlite:errmsg())))
        return nil, "clans.info_failed"
    end

    ex_stmt:bind_values(user_id)

    for row in ex_stmt:nrows() do
        if type(row.clan_id) == "number" and row.clan_id % 1 == 0
            and type(row.contribution) == "number" and row.contribution > 0 then
            deposits[#deposits + 1] = {
                clan_id = row.clan_id,
                clan_name = type(row.clan_name) == "string" and row.clan_name or nil,
                contribution = row.contribution
            }
        end
    end

    local quests = {}

    if clan then
        local quest_stmt, quest_err = sqlite:prepare([[
            SELECT quest_key, level, progress
            FROM clan_quests
            WHERE clan_id = ?
        ]])

        if not quest_stmt then
            logs:write("error", string.format(
                "[services/clans/info.lua] Не удалось подготовить запрос квестов. clan_id: %d, ошибка: %s",
                    clan.id, tostring(quest_err or sqlite:errmsg())))
            return nil, "clans.info_failed"
        end

        quest_stmt:bind_values(clan.id)

        local quest_data = {}

        for row in quest_stmt:nrows() do
            if type(row.quest_key) == "string" and clans_progress_constants.REQUIREMENTS[row.quest_key] then
                quest_data[row.quest_key] = {
                    level = row.level,
                    progress = row.progress
                }
            end
        end

        for i = 1, #clans_progress_constants.QUEST_ORDER do
            local quest_key = clans_progress_constants.QUEST_ORDER[i]
            local data = quest_data[quest_key]

            if data then
                quests[#quests + 1] = clans_progress_quest_row(quest_key, data.level, data.progress)
            else
                quests[#quests + 1] = clans_progress_quest_row(quest_key, 0, 0)
            end
        end
    end

    return {
        clan = clan,
        members = members,
        quests = quests,
        deposits = deposits,
        next_maintenance_at = maintenance_next()
    }
end

return info