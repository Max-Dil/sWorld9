-- game/tasks/works/liders.lua
local logs = require("luhtp.logs")
local make_task = require("tasks.lib.loop")
local liders_recalc = require("services.liders.recalc")
local liders_send = require("services.liders.send")

local seconds_per_hour = 3600

local process = function ()
    local updated, players, recalc_err = liders_recalc()

    if type(updated) ~= "number" then
        logs:write("error", string.format(
            "[tasks/works/liders.lua] Ошибка пересчёта ценности. код: %s",
                tostring(recalc_err)))
        return
    end

    local updated_at = os.date("!%Y-%m-%dT%H:%M:%SZ")
    local sent, send_err = liders_send(players, updated_at)

    if type(sent) ~= "number" then
        logs:write("error", string.format(
            "[tasks/works/liders.lua] Ошибка отправки ценностей в main. код: %s",
                tostring(send_err)))
        return
    end

    logs:write("info", string.format(
        "[tasks/works/liders.lua] Дневная задача лидеров выполнена. пересчитано: %d, отправлено: %d",
            updated, sent))
end

local task = make_task({
    scope = "tasks/works/liders.lua",
    interval_key = "LIDERS_INTERVAL_HOURS",
    default_interval = 24,
    interval_scale = seconds_per_hour,
    state_key = "LIDERS_STATE_PATH",
    default_state_path = "data/liders.txt",
    process = process
})

local exports = {}

exports.init = task.init
exports.close = task.close
exports.run = process

return exports