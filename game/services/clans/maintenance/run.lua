-- game/services/clans/maintenance/run.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local transaction = require("services.transaction")
local rate = require("services.clans.maintenance.rate")

local run = function ()
    local percent = rate()
    local updated = 0
    local tx_error

    local tx_callback = function ()
        local res, err = sqlite:execute([[
            UPDATE clans
            SET bank = bank - CAST(bank * ? AS INTEGER) / 100
            WHERE CAST(bank * ? AS INTEGER) / 100 > 0
        ]], percent, percent)

        if res ~= sqlite.DONE then
            tx_error = "clans.maintenance_failed"
            logs:write("error", string.format(
                "[services/clans/maintenance/run.lua] Не удалось списать содержание. код: %s, ошибка: %s",
                    tostring(res), tostring(err or sqlite:errmsg())))
            error(tx_error)
        end

        updated = sqlite:changes()
    end

    local ok, tx_err = transaction("services/clans/maintenance.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/clans/maintenance/run.lua] Списание содержания не выполнено. ошибка: %s",
                tostring(tx_error or tx_err)))
        return nil, tx_error or "clans.maintenance_failed"
    end

    logs:write("info", string.format(
        "[services/clans/maintenance/run.lua] Содержание кланов списано. процент: %d, кланов: %d",
            percent, updated))

    return updated
end

return run