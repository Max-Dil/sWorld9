-- game/services/clans/progress/add.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local messages = require("rest.ws.modules.messages")
local ws_constants = require("rest.ws.modules.constants")
local constants = require("services.clans.progress.constants")
local round2 = require("services.clans.progress.round2")
local scale = require("services.clans.progress.scale")
local pay_rewards = require("services.clans.progress.pay_rewards")

local add = function (user_id, quest_key, amount)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id == 0 then
        return
    end

    if type(quest_key) ~= "string" or constants.REQUIREMENTS[quest_key] == nil then
        logs:write("warning", string.format(
            "[services/clans/progress/add.lua] Неизвестный квест. user_id: %d, quest_key: %s",
                user_id, tostring(quest_key)))
        return
    end

    if type(amount) ~= "number" or amount <= 0 then
        return
    end

    amount = round2(amount)

    if amount <= 0 then
        return
    end

    local pushes = {}

    local tx_callback = function ()
        local clan_stmt, clan_err = sqlite:prepare([[
            SELECT clan_id
            FROM clan_members
            WHERE user_id = ? AND role != 'ex'
            LIMIT 1
        ]])

        if not clan_stmt then
            logs:write("error", string.format(
                "[services/clans/progress/add.lua] Не удалось подготовить запрос членства. user_id: %d, ошибка: %s",
                    user_id, tostring(clan_err or sqlite:errmsg())))
            error("clans.progress_prepare_failed")
        end

        clan_stmt:bind_values(user_id)
        local clan_res = clan_stmt:step()

        if clan_res == sqlite.DONE then
            return
        end

        if clan_res ~= sqlite.ROW then
            logs:write("error", string.format(
                "[services/clans/progress/add.lua] Ошибка чтения членства. user_id: %d, код: %s",
                    user_id, tostring(clan_res)))
            error("clans.progress_execute_failed")
        end

        local clan_id = clan_stmt:get_value(0)

        if type(clan_id) ~= "number" or clan_id % 1 ~= 0 or clan_id < 1 then
            logs:write("error", string.format(
                "[services/clans/progress/add.lua] Некорректный id клана. user_id: %d, clan_id: %s",
                    user_id, tostring(clan_id)))
            error("clans.progress_data_invalid")
        end

        local quest_stmt, quest_err = sqlite:prepare([[
            SELECT level, progress
            FROM clan_quests
            WHERE clan_id = ? AND quest_key = ?
        ]])

        if not quest_stmt then
            logs:write("error", string.format(
                "[services/clans/progress/add.lua] Не удалось подготовить запрос квеста. clan_id: %d, quest_key: %s, ошибка: %s",
                    clan_id, quest_key, tostring(quest_err or sqlite:errmsg())))
            error("clans.progress_prepare_failed")
        end

        quest_stmt:bind_values(clan_id, quest_key)
        local quest_res = quest_stmt:step()

        if quest_res == sqlite.DONE then
            logs:write("warning", string.format(
                "[services/clans/progress/add.lua] Квест клана не найден. clan_id: %d, quest_key: %s",
                    clan_id, quest_key))
            return
        end

        if quest_res ~= sqlite.ROW then
            logs:write("error", string.format(
                "[services/clans/progress/add.lua] Ошибка чтения квеста. clan_id: %d, quest_key: %s, код: %s",
                    clan_id, quest_key, tostring(quest_res)))
            error("clans.progress_execute_failed")
        end

        local level = quest_stmt:get_value(0)
        local progress = quest_stmt:get_value(1)

        if type(level) ~= "number" or level % 1 ~= 0 or level < 0
            or type(progress) ~= "number" or progress < 0 then
            logs:write("error", string.format(
                "[services/clans/progress/add.lua] Некорректные данные квеста. clan_id: %d, quest_key: %s, level: %s, progress: %s",
                    clan_id, quest_key, tostring(level), tostring(progress)))
            error("clans.progress_data_invalid")
        end

        local requirement = math.floor(constants.REQUIREMENTS[quest_key] * scale(level))
        local new_progress = round2(progress + amount)

        if new_progress < requirement then
            local upd_res, upd_err = sqlite:execute([[
                UPDATE clan_quests
                SET progress = ?
                WHERE clan_id = ? AND quest_key = ? AND level = ?
            ]], new_progress, clan_id, quest_key, level)

            if upd_res ~= sqlite.DONE then
                logs:write("error", string.format(
                    "[services/clans/progress/add.lua] Не удалось обновить прогресс. clan_id: %d, quest_key: %s, код: %s, ошибка: %s",
                        clan_id, quest_key, tostring(upd_res), tostring(upd_err or sqlite:errmsg())))
                error("clans.progress_execute_failed")
            end

            return
        end

        local done_res, done_err = sqlite:execute([[
            UPDATE clan_quests
            SET level = level + 1, progress = 0
            WHERE clan_id = ? AND quest_key = ? AND level = ?
        ]], clan_id, quest_key, level)

        if done_res ~= sqlite.DONE or sqlite:changes() ~= 1 then
            logs:write("error", string.format(
                "[services/clans/progress/add.lua] Не удалось повысить уровень квеста. clan_id: %d, quest_key: %s, уровень: %d, код: %s, ошибка: %s",
                    clan_id, quest_key, level, tostring(done_res), tostring(done_err or sqlite:errmsg())))
            error("clans.progress_execute_failed")
        end

        pay_rewards(clan_id, quest_key, level, pushes)

        logs:write("info", string.format(
            "[services/clans/progress/add.lua] Квест клана выполнен. clan_id: %d, quest_key: %s, уровень: %d, требование: %d",
                clan_id, quest_key, level, requirement))
    end

    local ok, tx_err = transaction("services/clans/progress.lua", tx_callback)

    if not ok then
        logs:write("warning", string.format(
            "[services/clans/progress/add.lua] Прогресс квеста не зачтён. user_id: %d, quest_key: %s, amount: %s, ошибка: %s",
                user_id, quest_key, tostring(amount), tostring(tx_err)))
        return
    end

    for i = 1, #pushes do
        messages.send(pushes[i], ws_constants.user_get_data)
    end
end

return add