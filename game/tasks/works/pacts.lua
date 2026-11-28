-- game/tasks/works/pacts.lua
local logs = require("luhtp.logs")
local make_task = require("tasks.lib.loop")
local pacts_cleanup = require("services.pacts.cleanup")

local process = function ()
    local res, err = pacts_cleanup()

    if not res then
        logs:write("error", string.format(
            "[tasks/works/pacts.lua] Очистка пактов не выполнена. код: %s",
                tostring(err)))
        return
    end
end

local task = make_task({
    scope = "tasks/works/pacts.lua",
    interval_key = "PACTS_CLEANUP_INTERVAL_SEC",
    default_interval = 60,
    state_key = "PACTS_CLEANUP_STATE_PATH",
    default_state_path = "data/pacts.txt",
    first_wait = 0,
    process = process
})

local exports = {}

exports.init = task.init
exports.close = task.close
exports.run = process

return exports