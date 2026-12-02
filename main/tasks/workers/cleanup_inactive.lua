-- main/tasks/workers/cleanup_inactive.lua
local make_task = require("tasks.lib.loop")
local cleanup = require("services.user.cleanup_inactive")

local task = make_task({
    scope = "tasks/workers/cleanup_inactive.lua",
    interval_key = "CLEANUP_INTERVAL",
    default_interval = 3600,
    state_key = "CLEANUP_STATE_PATH",
    default_state_path = "data/cleanup_inactive.txt",
    process = cleanup
})

local exports = {}

exports.init = task.init
exports.close = task.close
exports.run = cleanup

return exports