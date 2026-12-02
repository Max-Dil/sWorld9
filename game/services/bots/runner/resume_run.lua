-- game/services/bots/runner/resume_run.lua
local logs = require("luhtp.logs")
local luhtp = require("luhtp.init")
local bots_store_get_pending = require("services.bots.store.get_pending")
local bots_store_is_busy = require("services.bots.store.is_busy")
local bots_store_get = require("services.bots.store.get")
local bots_store_clear_pending = require("services.bots.store.clear_pending")
local bots_store_clear_busy = require("services.bots.store.clear_busy")
local bots_config = require("services.bots.config")

local resume_run = function (bot)
    if type(bot) ~= "table" or type(bot.id) ~= "number" then
        logs:write("warning",
            string.format("[services/bots/runner/resume_run.lua] Некорректный объект бота. Тип: %s",
                type(bot)))
        return nil, "bots.bot_invalid"
    end

    local delay_ms = bots_config.resume_delay_seconds() * 1000

    luhtp.spawn(function ()
        luhtp.sleep(delay_ms)

        local pending = bots_store_get_pending(bot.id)

        if not pending then
            return
        end

        if bots_store_is_busy(bot.id) then
            logs:write("warning",
                string.format("[services/bots/runner/resume_run.lua] Бот занят, продолжение этапа отложено. bot_id: %d",
                    bot.id))
            return
        end

        local fresh, fresh_err = bots_store_get(bot.id)

        if not fresh then
            logs:write("warning",
                string.format("[services/bots/runner/resume_run.lua] Бот не найден для продолжения этапа. bot_id: %d, ошибка: %s",
                    bot.id, tostring(fresh_err)))
            return
        end

        if fresh.enabled ~= 1 then
            logs:write("info",
                string.format("[services/bots/runner/resume_run.lua] Бот выключен, продолжение этапа пропущено. bot_id: %d",
                    bot.id))
            bots_store_clear_pending(bot.id)
            return
        end

        local bots_runner_run_bot = require("services.bots.runner.run_bot")
        local ok, err = pcall(bots_runner_run_bot, fresh)

        if not ok then
            logs:write("error",
                string.format("[services/bots/runner/resume_run.lua] Критическая ошибка продолжения тика бота. bot_id: %d, ошибка: %s",
                    bot.id, tostring(err)))
            bots_store_clear_busy(bot.id)
        end
    end)

    return true
end

return resume_run