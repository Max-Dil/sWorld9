-- tasks/works/quests_daily.lua
local logs = require("luhtp.logs")
local make_task = require("tasks.lib.loop")
local daily_run = require("services.quests.daily.run")

local process = function ()
    local updated, err = daily_run()

    if not updated then
        logs:write("error", string.format(
            "[tasks/works/quests_daily.lua] Выдача ежедневных квестов не выполнена. код: %s",
                tostring(err)))
    end
end

local task = make_task({
    scope = "tasks/works/quests_daily.lua",
    interval_key = "QUESTS_DAILY_INTERVAL_SEC",
    default_interval = 3600,
    state_key = "QUESTS_DAILY_STATE_PATH",
    default_state_path = "data/quests_daily.txt",
    first_wait = 60,
    process = process
})

local exports = {}

exports.init = task.init
exports.close = task.close
exports.run = process

return exports