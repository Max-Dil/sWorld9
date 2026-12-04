-- game/tasks/works/clan_maintenance.lua
local logs = require("luhtp.logs")
local make_task = require("tasks.lib.loop")
local maintenance_run = require("services.clans.maintenance.run")
local maintenance_set_next = require("services.clans.maintenance.set_next")

local process = function ()
    local updated, err = maintenance_run()

    if not updated then
        logs:write("error", string.format(
            "[tasks/works/clan_maintenance.lua] Не удалось списать содержание кланов. код: %s",
                tostring(err)))
    end
end

local task = make_task({
    scope = "tasks/works/clan_maintenance.lua",
    interval_key = "CLAN_MAINTENANCE_INTERVAL_SEC",
    default_interval = 604800,
    state_key = "CLAN_MAINTENANCE_STATE_PATH",
    default_state_path = "data/clan_maintenance.txt",
    on_schedule = maintenance_set_next,
    process = process
})

local exports = {}

exports.init = task.init
exports.close = task.close
exports.run = process

return exports