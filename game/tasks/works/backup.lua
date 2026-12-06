-- game/tasks/works/backup.lua
local config = require("libs.config")
local luhtp = require("luhtp.init")
local logs = require("luhtp.logs")
local make_task = require("tasks.lib.loop")
local constants = require("services.backup.constants")
local snapshot_start = require("services.backup.snapshot.start")
local snapshot_step = require("services.backup.snapshot.step")
local snapshot_cancel = require("services.backup.snapshot.cancel")
local snapshot_prune = require("services.backup.snapshot.prune")

local format = string.format
local type = type

local process = function ()
    local started, start_err = snapshot_start()

    if not started then
        logs:write("error",
            format("[tasks/works/backup.lua] Не удалось начать снимок базы. код: %s",
                tostring(start_err)))
        return
    end

    local pages = config.get_number("BACKUP_PAGE_STEP")

    if not pages or pages % 1 ~= 0 or pages < 1 then
        pages = constants.PAGE_STEP_DEFAULT
    end

    local sleep_ms = config.get_number("BACKUP_STEP_INTERVAL_MS")

    if not sleep_ms or sleep_ms < 0 then
        sleep_ms = constants.STEP_INTERVAL_MS_DEFAULT
    end

    while true do
        local done, step_err = snapshot_step(pages)

        if done == nil then
            logs:write("error",
                format("[tasks/works/backup.lua] Ошибка постраничного снимка базы. код: %s",
                    tostring(step_err)))
            snapshot_cancel()
            return
        end

        if done then
            local pruned, prune_err = snapshot_prune()

            if not pruned then
                logs:write("error",
                    format("[tasks/works/backup.lua] Ошибка ротации снимков. код: %s",
                        tostring(prune_err)))
            end

            return
        end

        luhtp.sleep(sleep_ms)
    end
end

local first_wait = config.get_number("BACKUP_START_DELAY_SEC")

if not first_wait or first_wait % 1 ~= 0 or first_wait < 0 then
    first_wait = constants.START_DELAY_SEC_DEFAULT
end

local task = make_task({
    scope = "tasks/works/backup.lua",
    interval_key = "BACKUP_INTERVAL_HOURS",
    default_interval = constants.INTERVAL_HOURS_DEFAULT,
    interval_scale = 3600,
    state_key = "BACKUP_STATE_PATH",
    default_state_path = constants.STATE_PATH_DEFAULT,
    first_wait = first_wait,
    process = process
})

local enabled = config.get_bool("BACKUP_ENABLED")

if enabled == nil then
    enabled = true
end

local exports = {}

exports.init = task.init
exports.close = task.close
exports.run = process
exports.enabled = enabled

return exports