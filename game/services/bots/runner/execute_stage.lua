-- game/services/bots/runner/execute_stage.lua
local logs = require("luhtp.logs")
local bots_store_log_add = require("services.bots.store.log_add")
local bots_executor_execute = require("services.bots.executor.execute")
local bots_runner_constants = require("services.bots.runner.constants")

local execute_stage = function (bot, tick_at, stage, actions, modules_state, input_bytes, raw, did)
    if type(bot) ~= "table" or type(bot.id) ~= "number" or type(bot.user_id) ~= "number" then
        logs:write("warning",
            string.format("[services/bots/runner/execute_stage.lua] Некорректный объект бота. Тип: %s",
                type(bot)))
        return nil, "bots.bot_invalid"
    end

    if type(tick_at) ~= "number" or tick_at % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/runner/execute_stage.lua] Некорректный tick_at. bot_id: %d, tick_at: %s",
                bot.id, tostring(tick_at)))
        return nil, "bots.tick_invalid"
    end

    if type(stage) ~= "number" or stage % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/runner/execute_stage.lua] Некорректный stage. bot_id: %d, stage: %s",
                bot.id, tostring(stage)))
        return nil, "bots.stage_invalid"
    end

    if type(actions) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/runner/execute_stage.lua] Действия бота не являются массивом. bot_id: %d, этап: %d, тип: %s",
                bot.id, stage, type(actions)))
        actions = {}
    end

    local label = "stage " .. tostring(stage)
    local ok, results, summary = pcall(bots_executor_execute, bot.user_id, actions, label, modules_state)

    if not ok then
        local err_text = tostring(results)

        if #err_text > bots_runner_constants.max_report then
            err_text = err_text:sub(1, bots_runner_constants.max_report) .. "...(обрезано)"
        end

        logs:write("error",
            string.format("[services/bots/runner/execute_stage.lua] Краш исполнителя действий бота. bot_id: %d, этап: %d, ошибка: %s",
                bot.id, stage, err_text))
        bots_store_log_add(bot.id, tick_at, stage, "error", err_text)
        return nil, "bots.executor_crashed"
    end

    if type(results) ~= "table" or type(summary) ~= "string" then
        logs:write("error",
            string.format("[services/bots/runner/execute_stage.lua] Исполнитель вернул некорректные данные. bot_id: %d, этап: %d, ошибка: %s",
                bot.id, stage, tostring(summary)))
        bots_store_log_add(bot.id, tick_at, stage, "error", "executor returned invalid data")
        return nil, "bots.executor_invalid"
    end

    local report = summary

    if #results > 0 then
        report = summary .. "\n" .. table.concat(results, "\n")
    end

    if #report > bots_runner_constants.max_report then
        report = report:sub(1, bots_runner_constants.max_report) .. "...(обрезано)"
    end

    if type(did) == "table" then
        local did_len = #did
        local prefix = "s" .. tostring(stage) .. ": "

        for i = 1, #results do
            if did_len >= bots_runner_constants.max_did then
                break
            end

            did_len = did_len + 1
            did[did_len] = prefix .. results[i]
        end
    end

    bots_store_log_add(bot.id, tick_at, stage, "actions", report)
    bots_store_log_add(bot.id, tick_at, stage, "info", string.format(
        "%s, промт: %d байт, ответ: %d байт", summary, input_bytes or 0, type(raw) == "string" and #raw or 0))

    return report
end

return execute_stage