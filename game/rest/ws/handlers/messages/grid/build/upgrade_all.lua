-- game/rest/ws/handlers/messages/grid/build/upgrade_all.lua
local logs = require("luhtp.logs")
local build_upgrade_all = require("services.grid.build.upgrade_all")
local grid_get = require("services.grid.get")
local messages = require("rest.ws.modules.messages")

local upgrade_all = function (result, data, ws)
    local user_id = ws.user_id
    local build_type = data.build_type

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/upgrade_all.lua] Некорректный user_id. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        result.error = "common.user_id_invalid"
        return
    end

    if type(build_type) ~= "number" or build_type % 1 ~= 0 then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/upgrade_all.lua] Некорректный тип здания. user_id: %d, build_type: %s, тип: %s",
                user_id, tostring(build_type), type(build_type)))
        result.error = "build.type_invalid"
        return
    end

    local upgraded, positions, reason = build_upgrade_all(user_id, build_type)

    if not upgraded then
        logs:write("warning",
            string.format("[rest/ws/handlers/messages/grid/build/upgrade_all.lua] Массовое улучшение не выполнено. user_id: %d, build_type: %d, ошибка: %s",
                user_id, build_type, tostring(positions)))
        result.error = positions or "build.upgrade_failed"
        return
    end

    for i = 1, #positions do
        local cell, cell_err = grid_get(positions[i].x, positions[i].y)

        if cell then
            messages.send_visible("cell_update", cell, positions[i].x, positions[i].y)
        else
            logs:write("warning",
                string.format("[rest/ws/handlers/messages/grid/build/upgrade_all.lua] Не удалось получить данные клетки. user_id: %d, X: %d, Y: %d, ошибка: %s",
                    user_id, positions[i].x, positions[i].y, tostring(cell_err)))
        end
    end

    logs:write("info",
        string.format("[rest/ws/handlers/messages/grid/build/upgrade_all.lua] Массовое улучшение выполнено. user_id: %d, build_type: %d, улучшено: %d",
            user_id, build_type, upgraded))

    result.data = { upgraded = upgraded, reason = reason }
end

return upgrade_all