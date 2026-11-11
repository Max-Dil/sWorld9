-- game/services/grid/city/create.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")
local generate_name = require("libs.generate_name")

local create = function (x, y, language)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/city/create.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/city/create.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    if language == nil or language == "" then
        language = "en"
    end

    if type(language) ~= "string" or (language ~= "en" and language ~= "ru") then
        logs:write("warning",
            string.format("[services/grid/city/create.lua] language должен быть en или ru. language: %s, тип: %s",
                tostring(language), type(language)))
        return nil, "common.language_invalid"
    end

    local stmt, err = sqlite:prepare([[
        INSERT INTO cities (x, y, city_name)
        VALUES (?, ?, ?);
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/grid/city/create.lua] Ошибка подготовки запроса к бд. Ошибка: %s",
                tostring(err)))
        return nil, "common.prepare_failed"
    end

    local city_name = generate_name(language)

    stmt:bind_values(x, y, city_name)

    local res = stmt:step()

    if res ~= sqlite.DONE then
        logs:write("error",
            string.format("[services/grid/city/create.lua] Ошибка создания нового города. Ошибка: %s, X: %d, Y: %d, name: %s",
                tostring(sqlite:errmsg()), x, y, tostring(city_name)))
        return nil, "city.create_failed"
    end

    logs:write("info",
        string.format("[services/grid/city/create.lua] Создан новый город. X: %d, Y: %d, NAME: %s",
            x, y, city_name))

    return true
end

return create