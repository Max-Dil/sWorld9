-- game/services/user/admin/exec_lua.lua
local logs = require("luhtp.logs")

local CHUNKNAME = "=admin_script"

local run = function (code, params)
    if type(code) ~= "string" or code == "" then
        logs:write("warning",
            "[services/user/admin/exec_lua.lua] Код скрипта пустой или не является строкой.")
        return nil, "admin.code_invalid"
    end

    if params ~= nil and type(params) ~= "table" then
        logs:write("warning", string.format(
            "[services/user/admin/exec_lua.lua] Параметры не являются таблицей. тип: %s",
                type(params)))
        return nil, "admin.params_invalid"
    end

    local output = {}
    local n_output = 0

    local log_line = function (...)
        local n = select("#", ...)
        if n == 1 then
            n_output = n_output + 1
            output[n_output] = tostring(select(1, ...))
            return
        end
        local parts = {}
        for i = 1, n do
            parts[i] = tostring(select(i, ...))
        end
        n_output = n_output + 1
        output[n_output] = table.concat(parts, " ")
    end

    local env = setmetatable({
        params = params or {},
        log = log_line,
        print = log_line
    }, { __index = _G })

    local chunk, load_err = loadstring(code, CHUNKNAME)
    if not chunk then
        return {
            ok = false,
            duration = 0,
            output = output,
            error = tostring(load_err)
        }
    end

    setfenv(chunk, env)

    local started = os.clock()
    local ok, res = pcall(chunk)
    local duration = math.floor((os.clock() - started) * 1000)

    if not ok then
        return {
            ok = false,
            duration = duration,
            output = output,
            error = tostring(res)
        }
    end

    if res ~= nil then
        n_output = n_output + 1
        output[n_output] = "return: " .. tostring(res)
    end

    return {
        ok = true,
        duration = duration,
        output = output
    }
end

return run