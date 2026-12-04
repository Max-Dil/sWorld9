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
local build_type_id = require("states.build.type_id")
local unit_type_id = require("states.unit.type_id")
local user_get_key = require("services.user.get_key")
local user_set_key = require("services.user.set_key")
local normalize_language = require("libs.language")
local quest_state_create = require("services.quests.state.create")
local quest_grant_fill = require("services.quests.grant.fill")
local quest_grant_new_context = require("services.quests.grant.new_context")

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

local spawn = function (user_id, language)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/spawn/spawn.lua] user_id должен быть целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end

    local language, lang_err = normalize_language(language)

    if not language then
        return nil, lang_err
    end

    local tx_error
    local released

    local tx_callback = function ()
        do
            local count, err = user_get_key(user_id, "count_cells")

            if not count then
                tx_error = err or "spawn.check_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Ошибка проверки клеток игрока. user_id: %d, ошибка: %s",
                        user_id, tostring(err)))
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
            local ok, list, err = user_reset(user_id)

            if not ok then
                tx_error = err or "spawn.reset_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Ошибка сброса данных игрока. user_id: %d, ошибка: %s",
                        user_id, tostring(err)))
                error(tx_error)
            end

            released = list
        end

        local x
        local y

        do
            local stmt, err = sqlite:prepare("SELECT 1 FROM cells LIMIT 1;")

            if not stmt then
                tx_error = "spawn.world_check_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Ошибка подготовки запроса проверки клеток мира. ошибка: %s",
                        tostring(err)))
                error(tx_error)
            end

            local res = stmt:step()

            if res ~= sqlite.ROW and res ~= sqlite.DONE then
                tx_error = "spawn.world_check_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Ошибка проверки клеток мира. код: %s, ошибка: %s",
                        tostring(res), tostring(sqlite:errmsg())))
                error(tx_error)
            end

            if res == sqlite.DONE then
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
                    string.format("[services/grid/spawn/spawn.lua] Не удалось получить тип здания capital"))
                error(tx_error)
            end

            local ok, err = build_create(x, y, capital_type, 1)

            if not ok then
                tx_error = err or "build.create_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Ошибка создания столицы. X: %d, Y: %d, ошибка: %s",
                        x, y, tostring(err)))
                error(tx_error)
            end
        end

        do
            local tank_type = unit_type_id.tank

            if type(tank_type) ~= "number" then
                tx_error = "spawn.army_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Не удалось получить тип юнита tank"))
                error(tx_error)
            end

            local ok, err = unit_create(x, y, tank_type, 1, user_id)

            if not ok then
                tx_error = err or "unit.create_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Ошибка создания стартовой армии. X: %d, Y: %d, user_id: %d, ошибка: %s",
                        x, y, user_id, tostring(err)))
                error(tx_error)
            end
        end

        do
            local created = 0

            for i = 1, #directions do
                if created >= 4 then
                    break
                end

                local nx = x + directions[i][1]
                local ny = y + directions[i][2]

                if not cell_check(nx, ny) then
                    local ok, err = cell_create(nx, ny, user_id, 10000, 10000, 10000, 10000)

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

            if created < 4 then
                tx_error = "spawn.no_free_neighbors"
                logs:write("warning",
                    string.format("[services/grid/spawn/spawn.lua] Недостаточно свободных клеток вокруг спавна. user_id: %d, X: %d, Y: %d, создано: %d",
                        user_id, x, y, created))
                error(tx_error)
            end
        end

        do
            local ok, err = city_create(x, y, language)

            if not ok then
                tx_error = err or "city.create_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Ошибка создания города. X: %d, Y: %d, ошибка: %s",
                        x, y, tostring(err)))
                error(tx_error)
            end
        end

        do
            local ok, err = user_set_key(user_id, "capital_X = ?, capital_Y = ?, count_cells = 5",
                { x, y })

            if not ok then
                tx_error = err or "spawn.user_update_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Ошибка обновления данных игрока после спавна. user_id: %d, X: %d, Y: %d, ошибка: %s",
                        user_id, x, y, tostring(err)))
                error(tx_error)
            end
        end

        do
            local ok, err = quest_state_create(user_id, os.time())

            if not ok then
                tx_error = err or "quests.state_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Ошибка создания состояния квестов. user_id: %d, ошибка: %s",
                        user_id, tostring(err)))
                error(tx_error)
            end

            local ctx = quest_grant_new_context(user_id)

            if not ctx then
                tx_error = "quests.fill_failed"
                logs:write("error",
                    string.format("[services/grid/spawn/spawn.lua] Ошибка контекста квестов. user_id: %d",
                        user_id))
                error(tx_error)
            end

            quest_grant_fill(user_id, ctx)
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
        string.format("[services/grid/spawn/spawn.lua] Полный спавн выполнен. user_id: %d, language: %s, освобождено клеток: %d",
            user_id, language, #released))

    return true, released
end

return spawn