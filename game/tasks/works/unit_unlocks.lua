-- game/tasks/works/unit_unlocks.lua
local logs = require("luhtp.logs")
local make_task = require("tasks.lib.loop")
local unit_locks = require("services.grid.unit.locks")
local unit_unlock = require("services.grid.unit.unlock")
local grid_get = require("services.grid.get")
local messages = require("rest.ws.modules.messages")

local process = function ()
    local locks, err = unit_locks()
    if not locks then
        logs:write("error", string.format(
            "[tasks/works/unit_unlocks.lua] Не удалось получить блокировки юнитов. код: %s",
                tostring(err)))
        return
    end

    local now = os.time()
    local unlocked = 0

    for i = 1, #locks do
        local row = locks[i]

        if type(row) ~= "table"
            or type(row.x) ~= "number" or row.x % 1 ~= 0
            or type(row.y) ~= "number" or row.y % 1 ~= 0
            or type(row.unit_timer) ~= "number" then
            logs:write("warning", string.format(
                "[tasks/works/unit_unlocks.lua] Некорректная запись блокировки юнита. x: %s, y: %s, unit_timer: %s",
                    tostring(type(row) == "table" and row.x or nil), tostring(type(row) == "table" and row.y or nil), tostring(type(row) == "table" and row.unit_timer or nil)))
        elseif row.unit_timer <= now then
            local ok, unlock_err = unit_unlock(row.x, row.y)
            if not ok then
                logs:write("error", string.format(
                    "[tasks/works/unit_unlocks.lua] Не удалось снять блокировку юнита. x: %d, y: %d, код: %s",
                        row.x, row.y, tostring(unlock_err)))
            else
                unlocked = unlocked + 1

                local cell = grid_get(row.x, row.y)
                if cell then
                    messages.send_visible("cell_update", cell, row.x, row.y)
                end

                logs:write("info", string.format(
                    "[tasks/works/unit_unlocks.lua] Время блокировки юнита истекло, блокировка снята. x: %d, y: %d, unit_timer: %d",
                        row.x, row.y, row.unit_timer))
            end
        end
    end

    logs:write("info", string.format(
        "[tasks/works/unit_unlocks.lua] Проверка блокировок юнитов завершена. всего: %d, снято: %d",
            #locks, unlocked))
end

local task = make_task({
    scope = "tasks/works/unit_unlocks.lua",
    interval_key = "UNIT_UNLOCK_INTERVAL_SEC",
    default_interval = 60,
    state_key = "UNIT_UNLOCK_STATE_PATH",
    default_state_path = "data/unit_unlocks.txt",
    first_wait = 0,
    process = process
})

local exports = {}

exports.init = task.init
exports.close = task.close
exports.run = process

return exports