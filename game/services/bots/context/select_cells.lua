-- game/services/bots/context/select_cells.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local select_cells = function (sql, params)
    if type(sql) ~= "string" or sql == "" then
        logs:write("warning",
            string.format("[services/bots/context/select_cells.lua] SQL запрос должен быть непустой строкой. Тип: %s",
                type(sql)))
        return nil, "common.sql_invalid"
    end

    if params ~= nil and type(params) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/context/select_cells.lua] Параметры запроса должны быть таблицей. Тип: %s",
                type(params)))
        return nil, "common.params_invalid"
    end

    local stmt, err = sqlite:prepare(sql)

    if not stmt then
        logs:write("error",
            string.format("[services/bots/context/select_cells.lua] Не удалось подготовить запрос клеток. Ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    if params and #params > 0 then
        stmt:bind_values(table.unpack(params, 1, #params))
    end

    local rows = {}

    for row in stmt:nrows() do
        if type(row.x) == "number" and type(row.y) == "number" then
            rows[#rows + 1] = row
        end
    end

    return rows
end

return select_cells