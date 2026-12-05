-- main/tasks/workers/premium_expire.lua
local make_task = require("tasks.lib.loop")
local expire = require("services.user.premium.expire")

local task = make_task({
    scope = "tasks/workers/premium_expire.lua",
    interval_key = "PREMIUM_EXPIRE_INTERVAL",
    default_interval = 3600,
    state_key = "PREMIUM_EXPIRE_STATE_PATH",
    default_state_path = "data/premium_expire.txt",
    process = expire
})

local exports = {}

exports.init = task.init
exports.close = task.close
exports.run = expire

return exports