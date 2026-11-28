-- game/tasks/works/build_unlocks.lua
local logs = require("luhtp.logs")
local make_task = require("tasks.lib.loop")
local build_locks = require("services.grid.build.locks")
local build_unlock = require("services.grid.build.unlock")
local grid_get = require("services.grid.get")
local messages = require("rest.ws.modules.messages")

local process = function ()
    local locks, err = build_locks()
    if not locks then
        logs:write("error", string.format(
            "[tasks/works/build_unlocks.lua] Не удалось получить блокировки зданий. код: %s",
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
            or type(row.build_timer) ~= "number" then
            logs:write("warning", string.format(
                "[tasks/works/build_unlocks.lua] Некорректная запись блокировки здания. x: %s, y: %s, build_timer: %s",
                    tostring(type(row) == "table" and row.x or nil), tostring(type(row) == "table" and row.y or nil), tostring(type(row) == "table" and row.build_timer or nil)))
        elseif row.build_timer <= now then
            local ok, unlock_err = build_unlock(row.x, row.y)
            if not ok then
                logs:write("error", string.format(
                    "[tasks/works/build_unlocks.lua] Не удалось снять блокировку здания. x: %d, y: %d, код: %s",
                        row.x, row.y, tostring(unlock_err)))
            else
                unlocked = unlocked + 1

                local cell = grid_get(row.x, row.y)
                if cell then
                    messages.send_visible("cell_update", cell, row.x, row.y)
                end

                logs:write("info", string.format(
                    "[tasks/works/build_unlocks.lua] Время блокировки здания истекло, блокировка снята. x: %d, y: %d, build_timer: %d",
                        row.x, row.y, row.build_timer))
            end
        end
    end

    logs:write("info", string.format(
        "[tasks/works/build_unlocks.lua] Проверка блокировок зданий завершена. всего: %d, снято: %d",
            #locks, unlocked))
end

local task = make_task({
    scope = "tasks/works/build_unlocks.lua",
    interval_key = "BUILD_UNLOCK_INTERVAL_SEC",
    default_interval = 60,
    state_key = "BUILD_UNLOCK_STATE_PATH",
    default_state_path = "data/build_unlocks.txt",
    first_wait = 0,
    process = process
})

local exports = {}

exports.init = task.init
exports.close = task.close
exports.run = process

return exports