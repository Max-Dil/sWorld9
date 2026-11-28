-- game/tasks/works/stats.lua
local logs = require("luhtp.logs")
local make_task = require("tasks.lib.loop")
local stats_snapshot = require("services.stats.snapshot")
local stats_report = require("services.stats.report")
local mail_cleanup = require("services.mail.cleanup")
local chat_cleanup = require("services.chat.cleanup")

local seconds_per_hour = 3600

local process = function ()
    local snapshots, snap_err = stats_snapshot()

    if type(snapshots) ~= "number" then
        logs:write("error", string.format(
            "[tasks/works/stats.lua] Ошибка снятия снапшотов. код: %s",
                tostring(snap_err)))
        snapshots = 0
    end

    local reports, rep_err = stats_report()

    if type(reports) ~= "number" then
        logs:write("error", string.format(
            "[tasks/works/stats.lua] Ошибка отправки отчётов. код: %s",
                tostring(rep_err)))
        reports = 0
    end

    local deleted, del_err = mail_cleanup()

    if type(deleted) ~= "number" then
        logs:write("error", string.format(
            "[tasks/works/stats.lua] Ошибка очистки сообщений. код: %s",
                tostring(del_err)))
        deleted = 0
    end

    local chat_deleted, chat_err = chat_cleanup()

    if type(chat_deleted) ~= "number" then
        logs:write("error", string.format(
            "[tasks/works/stats.lua] Ошибка очистки чата. код: %s",
                tostring(chat_err)))
        chat_deleted = 0
    end

    logs:write("info", string.format(
        "[tasks/works/stats.lua] Ежедневная задача выполнена. снапшотов: %d, отчётов: %d, удалено сообщений: %d, удалено сообщений чата: %d",
            snapshots, reports, deleted, chat_deleted))
end

local task = make_task({
    scope = "tasks/works/stats.lua",
    interval_key = "STATS_INTERVAL_HOURS",
    default_interval = 24,
    interval_scale = seconds_per_hour,
    state_key = "STATS_STATE_PATH",
    default_state_path = "data/stats.txt",
    process = process
})

local exports = {}

exports.init = task.init
exports.close = task.close
exports.run = process

return exports