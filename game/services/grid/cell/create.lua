-- game/services/grid/cell/create.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local cell_check = require("services.grid.cell.check")

local create = function (x, y, user_id)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/create.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "x должен быть целым числом"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/create.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "y должен быть целым числом"
    end
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/create.lua] id игрока должен быть целым числом. ID: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "id игрока должен быть целым числом"
    end

    local is_exists = cell_check(x, y)

    if is_exists then
        logs:write("warning",
            string.format("[services/grid/cell/create.lua] На этом месте пытались создать клетку, но место занято. X: %d, Y: %d, User_ID: %d",
                x, y, user_id))
        return nil, "На этом месте уже существует клетка"
    end

    local wood  = math.random(0, 10000)
    local stone = math.random(0, 7500)
    local iron  = math.random(0, 5000)
    local gold  = math.random(0, 2500)

    local stmt, err = sqlite:prepare([[
        INSERT INTO cells
        (
            user_id,
            x, y,

            wood,
            stone,
            iron,
            gold,

            defender,

            is_active
        )
        VALUES
        (
            ?,    -- user_id
            ?, ?, -- x, y

            ?,    -- wood
            ?,    -- stone
            ?,    -- iron
            ?,    -- gold

            1,    -- defender
            0     -- is_active
        );
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/grid/cell/create.lua] Ошибка подготовки запроса к бд. Ошибка: %s",
                tostring(err)))
        return nil, "Ошибка подготовки запроса бд"
    end

    stmt:bind_values(
        user_id,
        x, y,

        wood,
        stone,
        iron,
        gold
    )

    local res = stmt:step()

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/grid/cell/create.lua] Ошибка создания новой клетки. Ошибка: %s, User_ID: %d, X: %d, Y: %d, wood: %d, stone: %d, iron: %d, gold: %d",
                tostring(sqlite:errmsg()), user_id, x, y, wood, stone, iron, gold))
        return nil, "Ошибка создания новой клетки"
    end

    logs:write("info",
        string.format("[services/grid/cell/create.lua] Создана новая клетка. X: %d, Y: %d, User_ID: %d",
            x, y, user_id))

    return true
end

return create