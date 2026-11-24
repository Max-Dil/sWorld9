-- game/rest/ws/handlers/user/spawn.lua
local logs = require("luhtp.logs")
local spawn_spawn = require("services.grid.spawn.spawn")
local user_get_key = require("services.user.get_key")
local grid_get = require("services.grid.get")
local messages = require("rest.ws.modules.messages")

local spawn = function (result, data, ws)
    local user_id = ws.user_id

    local ok, released, err = spawn_spawn(user_id, data.language)

    if not ok then
        logs:write("warning",
            string.format("[rest/ws/handlers/user/spawn.lua] Спавн не выполнен. user_id: %d, ошибка: %s",
                user_id, tostring(released)))
        result.error = released
        return
    end

    if not released then
        logs:write("warning",
            string.format("[rest/ws/handlers/user/spawn.lua] Спавн не выполнен. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        result.error = err
        return
    end

    local x, x_err = user_get_key(user_id, "capital_X")

    if type(x) ~= "number" then
        logs:write("error",
            string.format("[rest/ws/handlers/user/spawn.lua] Не удалось получить capital_X. user_id: %d, ошибка: %s",
                user_id, tostring(x_err)))
        result.error = x_err or "user.not_found"
        return
    end

    local y, y_err = user_get_key(user_id, "capital_Y")

    if type(y) ~= "number" then
        logs:write("error",
            string.format("[rest/ws/handlers/user/spawn.lua] Не удалось получить capital_Y. user_id: %d, ошибка: %s",
                user_id, tostring(y_err)))
        result.error = y_err or "user.not_found"
        return
    end

    logs:write("info",
        string.format("[rest/ws/handlers/messages/user/spawn.lua] Игрок заспавнен. user_id: %d, X: %d, Y: %d, освобождено клеток: %d",
            user_id, x, y, #released))

    local cell = grid_get(x, y)
    if cell then
        messages.send_visible("cell_update", grid_get(x, y), x, y)
    end

    cell = grid_get(x - 1, y)
    if cell then
        messages.send_visible("cell_update", grid_get(x - 1, y), x - 1, y)
    end

    cell = grid_get(x, y - 1)
    if cell then
        messages.send_visible("cell_update", grid_get(x, y - 1), x, y - 1)
    end

    cell = grid_get(x + 1, y)
    if cell then
        messages.send_visible("cell_update", grid_get(x + 1, y), x + 1, y)
    end

    cell = grid_get(x, y + 1)
    if cell then
        messages.send_visible("cell_update", grid_get(x, y + 1), x, y + 1)
    end

    for i = 1, #released do
        local cell_data = grid_get(released[i].x, released[i].y)

        if cell_data then
            messages.send_visible("cell_update", cell_data, released[i].x, released[i].y)
        end
    end

    result.data = { x = x, y = y }
end

return spawn