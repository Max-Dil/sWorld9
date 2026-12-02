-- game/services/bots/runner/spawn_run.lua
local logs = require("luhtp.logs")
local luhtp = require("luhtp.init")
local bots_store_clear_busy = require("services.bots.store.clear_busy")
local bots_runner_run_bot = require("services.bots.runner.run_bot")

local spawn_run = function (bot)
    if type(bot) ~= "table" or type(bot.id) ~= "number" then
        logs:write("warning",
            string.format("[services/bots/runner/spawn_run.lua] Некорректный объект бота. Тип: %s",
                type(bot)))
        return nil, "bots.bot_invalid"
    end

    luhtp.spawn(function ()
        local ok, err = pcall(bots_runner_run_bot, bot)

        if not ok then
            logs:write("error",
                string.format("[services/bots/runner/spawn_run.lua] Критическая ошибка тика бота. bot_id: %d, ошибка: %s",
                    bot.id, tostring(err)))
            bots_store_clear_busy(bot.id)
        end
    end)

    return true
end

return spawn_run