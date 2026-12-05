-- main/tasks/workers/cleanup_logs.lua
local make_task = require("tasks.lib.loop")
local cleanup = require("services.logs.cleanup")

local task = make_task({
    scope = "tasks/workers/cleanup_logs.lua",
    interval_key = "CLEANUP_LOGS_INTERVAL",
    default_interval = 86400,
    state_key = "CLEANUP_LOGS_STATE_PATH",
    default_state_path = "data/cleanup_logs.txt",
    process = cleanup
})

local exports = {}

exports.init = task.init
exports.close = task.close
exports.run = cleanup

return exports