-- game/services/grid/spawn/spawn.lua
-- game/services/grid/spawn/spawn.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local transaction = require("services.transaction")
local user_reset = require("services.user.reset")
local cell_check = require("services.grid.cell.check")
local cell_create = require("services.grid.cell.create")
local city_create = require("services.grid.city.create")
local build_create = require("services.grid.build.create")
local unit_create = require("services.grid.unit.create")
local get_random = require("services.grid.spawn.get_random")
local build_type_id = require("states.build.id_type")
local unit_type_id = require("states.unit.id_type")

local NEIGHBOR_COUNT = 4
local NEIGHBOR_RESOURCE = 10000
local START_INFANTRY = 3
local START_BUILD_LEVEL = 1

local spawn = function (user_id, language)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id <= 0 then
        logs:write("warning",
            string.format("[services/grid/spawn/spawn.lua] user_id должен быть положительным целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end

    if language == nil or language == "" then
        language = "en"
    end

    if type(language) ~= "string" or (language ~= "en" and language ~= "ru") then
        logs:write("warning",
            string.format("[services/grid/spawn/spawn.lua] language должен быть en или ru. language: %s, тип: %s",
                tostring(language), type(language)))
        return nil, "common.language_invalid"
    end

    local tx_error

    local tx_callback = function ()
        do
            local stmt, err = sqlite:prepare("SELECT COUNT(*) FROM cells WHERE user_id = ?;")

            if not stmt then
                tx_error = "spawn.check_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Ошибка подготовки запроса проверки клеток игрока. user_id: %d, ошибка: %s",
                        user_id, tostring(err)))
                error(tx_error)
            end

            stmt:bind_values(user_id)

            local res = stmt:step()

            if res ~= sqlite.ROW then
                tx_error = "spawn.check_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Ошибка проверки клеток игрока. user_id: %d, код: %s, ошибка: %s",
                        user_id, tostring(res), tostring(sqlite:errmsg())))
                error(tx_error)
            end

            local count = stmt:get_value(0)

            if type(count) ~= "number" then
                tx_error = "spawn.check_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Некорректное количество клеток игрока. user_id: %d, count: %s",
                        user_id, tostring(count)))
                error(tx_error)
            end

            if count > 0 then
                tx_error = "spawn.player_has_cells"
                logs:write("warning",
                    string.format("[services/grid/spawn/spawn.lua] У игрока уже есть клетки. user_id: %d, count: %d",
                        user_id, count))
                error(tx_error)
            end
        end

        do
            local ok, err = user_reset(user_id)

            if not ok then
                tx_error = err or "spawn.reset_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Ошибка сброса данных игрока. user_id: %d, ошибка: %s",
                        user_id, tostring(err)))
                error(tx_error)
            end
        end

        local x
        local y

        do
            local stmt, err = sqlite:prepare("SELECT COUNT(*) FROM cells;")

            if not stmt then
                tx_error = "spawn.world_check_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Ошибка подготовки запроса проверки клеток мира. ошибка: %s",
                        tostring(err)))
                error(tx_error)
            end

            local res = stmt:step()

            if res ~= sqlite.ROW then
                tx_error = "spawn.world_check_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Ошибка проверки клеток мира. код: %s, ошибка: %s",
                        tostring(res), tostring(sqlite:errmsg())))
                error(tx_error)
            end

            local world_count = stmt:get_value(0)

            if type(world_count) ~= "number" then
                tx_error = "spawn.world_check_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Некорректное количество клеток мира. count: %s",
                        tostring(world_count)))
                error(tx_error)
            end

            if world_count == 0 then
                x = 0
                y = 0
            else
                local rx, ry, rerr = get_random()

                if not rx then
                    tx_error = rerr or "grid.spawn_random_failed"
                    logs:write("error",
                        string.format("[services/grid/spawn/spawn.lua] Ошибка получения случайного места спавна. user_id: %d, ошибка: %s",
                            user_id, tostring(rerr)))
                    error(tx_error)
                end

                x = rx
                y = ry
            end
        end

        do
            local ok, err = cell_create(x, y, user_id)

            if not ok then
                tx_error = err or "grid.cell_create_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Ошибка создания стартовой клетки. user_id: %d, X: %d, Y: %d, ошибка: %s",
                        user_id, x, y, tostring(err)))
                error(tx_error)
            end
        end

        do
            local capital_type = build_type_id.capital

            if type(capital_type) ~= "number" then
                tx_error = "spawn.capital_failed"
                logs:write("error",
                    "[services/grid/spawn/spawn.lua] Не удалось получить тип здания capital")
                error(tx_error)
            end

            local ok, err = build_create(x, y, capital_type, START_BUILD_LEVEL)

            if not ok then
                tx_error = err or "build.create_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Ошибка создания столицы. X: %d, Y: %d, ошибка: %s",
                        x, y, tostring(err)))
                error(tx_error)
            end
        end

        do
            local infantry_type = unit_type_id.unit

            if type(infantry_type) ~= "number" then
                tx_error = "spawn.army_failed"
                logs:write("error",
                    "[services/grid/spawn/spawn.lua] Не удалось получить тип юнита unit")
                error(tx_error)
            end

            local ok, err = unit_create(x, y, infantry_type, START_INFANTRY, user_id)

            if not ok then
                tx_error = err or "unit.create_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Ошибка создания стартовой армии. X: %d, Y: %d, user_id: %d, ошибка: %s",
                        x, y, user_id, tostring(err)))
                error(tx_error)
            end
        end

        do
            local directions = {
                { 1, 0 },
                { -1, 0 },
                { 0, 1 },
                { 0, -1 },
                { 1, 1 },
                { -1, -1 },
                { 1, -1 },
                { -1, 1 },
            }

            local created = 0

            for i = 1, #directions do
                if created >= NEIGHBOR_COUNT then
                    break
                end

                local nx = x + directions[i][1]
                local ny = y + directions[i][2]

                if not cell_check(nx, ny) then
                    local ok, err = cell_create(
                        nx, ny, user_id,
                        NEIGHBOR_RESOURCE, NEIGHBOR_RESOURCE, NEIGHBOR_RESOURCE, NEIGHBOR_RESOURCE)

                    if not ok then
                        tx_error = err or "grid.cell_create_failed"
                        logs:write("error",
                            string.format("[services/grid/spawn/spawn.lua] Ошибка создания клетки вокруг спавна. user_id: %d, X: %d, Y: %d, ошибка: %s",
                                user_id, nx, ny, tostring(err)))
                        error(tx_error)
                    end

                    created = created + 1
                end
            end

            if created < NEIGHBOR_COUNT then
                tx_error = "spawn.no_free_neighbors"
                logs:write("warning",
                    string.format("[services/grid/spawn/spawn.lua] Недостаточно свободных клеток вокруг спавна. user_id: %d, X: %d, Y: %d, создано: %d",
                        user_id, x, y, created))
                error(tx_error)
            end
        end

        do
            local ok, err = city_create(x, y)

            if not ok then
                tx_error = err or "city.create_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Ошибка создания города. X: %d, Y: %d, ошибка: %s",
                        x, y, tostring(err)))
                error(tx_error)
            end
        end

        do
            local total_cells = 1 + NEIGHBOR_COUNT

            local ok, err = sqlite:execute(
                "UPDATE users SET capital_X = ?, capital_Y = ?, count_cells = count_cells + ? WHERE id = ?;",
                x, y, total_cells, user_id)

            if ok ~= sqlite.DONE or sqlite:changes() == 0 then
                tx_error = "spawn.user_update_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Ошибка обновления данных игрока после спавна. user_id: %d, X: %d, Y: %d, код: %s, ошибка: %s",
                        user_id, x, y, tostring(ok), tostring(err) or tostring(sqlite:errmsg())))
                error(tx_error)
            end
        end
    end

    local ok, err = transaction("services/grid/spawn/spawn.lua", tx_callback)

    if not ok then
        local message = tx_error or tostring(err)

        logs:write("error",
            string.format("[services/grid/spawn/spawn.lua] Ошибка полного спавна. user_id: %d, ошибка: %s",
                user_id, message))

        return nil, message
    end

    logs:write("info",
        string.format("[services/grid/spawn/spawn.lua] Полный спавн выполнен. user_id: %d, language: %s",
            user_id, language))

    return true
end

return spawn