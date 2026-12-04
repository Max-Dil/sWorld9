-- game/services/user/admin/exec_sql.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local skip_empty = function (sql, pos)
    local len = #sql

    while pos <= len do
        local c = string.byte(sql, pos)

        if c == 32 or c == 9 or c == 10 or c == 13 then
            pos = pos + 1
        elseif c == 45 and string.byte(sql, pos + 1) == 45 then
            local nl = string.find(sql, "\n", pos + 2, true)
            if not nl then
                return len + 1
            end
            pos = nl + 1
        elseif c == 47 and string.byte(sql, pos + 1) == 42 then
            local close = string.find(sql, "*/", pos + 2, true)
            if not close then
                return len + 1
            end
            pos = close + 2
        else
            break
        end
    end

    return pos
end

local duration_ms = function (started)
    return math.floor((os.clock() - started) * 1000)
end

local execute_all = function (code)
    local rows = {}
    local n_rows = 0
    local columns = nil
    local changes = 0

    local len = #code
    local pos = skip_empty(code, 1)

    while pos <= len do
        local chunk = string.sub(code, pos)
        local stmt, tail = sqlite.db:prepare(chunk)

        if not stmt then
            local errmsg = type(tail) == "string" and tail ~= "" and tail or sqlite.db:errmsg()
            return {
                ok = false,
                error = errmsg,
                columns = columns,
                rows = rows,
                n_rows = n_rows,
                changes = changes
            }
        end

        local names = stmt:get_names()
        local ncols = names and #names or 0

        if ncols > 0 and not columns then
            columns = names
        end

        while true do
            local step = stmt:step()

            if step == sqlite.DONE then
                break
            end

            if step ~= sqlite.ROW then
                local errmsg = sqlite.db:errmsg()
                stmt:finalize()
                return {
                    ok = false,
                    error = errmsg,
                    columns = columns,
                    rows = rows,
                    n_rows = n_rows,
                    changes = changes
                }
            end

            if ncols > 0 then
                n_rows = n_rows + 1
                local row = table.new(ncols, 0)
                for i = 1, ncols do
                    local value = stmt:get_value(i - 1)
                    row[i] = value == nil and "NULL" or value
                end
                rows[n_rows] = row
            end
        end

        changes = changes + sqlite.db:changes()
        stmt:finalize()

        if not tail then
            break
        end

        local advanced = #chunk - #tail
        if advanced <= 0 then
            break
        end

        pos = skip_empty(code, pos + advanced)
    end

    return {
        ok = true,
        columns = columns,
        rows = rows,
        n_rows = n_rows,
        changes = changes
    }
end

local run = function (code)
    if type(code) ~= "string" or code == "" then
        logs:write("warning",
            string.format("[services/user/admin/exec_sql.lua] Код запроса пустой или не является строкой."))
        return nil, "admin.code_invalid"
    end

    local started = os.clock()
    local ok, res = pcall(execute_all, code)

    if not ok then
        logs:write("error", string.format(
            "[services/user/admin/exec_sql.lua] Исключение при выполнении запроса. ошибка: %s",
                tostring(res)))
        return {
            ok = false,
            duration = duration_ms(started),
            error = tostring(res),
            columns = nil,
            rows = {},
            n_rows = 0,
            changes = 0
        }
    end

    res.duration = duration_ms(started)

    return res
end

return run