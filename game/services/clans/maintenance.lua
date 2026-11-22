-- game/services/clans/maintenance.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local config = require("libs.config")
local transaction = require("services.transaction")

local DEFAULT_RATE = 10

local next_time = nil

local rate = function ()
    local value = config.get_number("CLAN_MAINTENANCE_RATE_PERCENT")

    if type(value) ~= "number" or value % 1 ~= 0 or value < 1 or value > 100 then
        logs:write("warning", string.format(
            "[services/clans/maintenance.lua] Некорректный процент содержания, используется значение по умолчанию. значение: %s",
                tostring(config.get("CLAN_MAINTENANCE_RATE_PERCENT"))))
        return DEFAULT_RATE
    end

    return value
end

local set_next = function (deadline)
    if type(deadline) ~= "number" or deadline % 1 ~= 0 or deadline < 0 then
        return
    end

    next_time = deadline
end

local next = function ()
    return next_time
end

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
                "[services/clans/maintenance.lua] Не удалось списать содержание. код: %s, ошибка: %s",
                    tostring(res), tostring(err or sqlite:errmsg())))
            error(tx_error)
        end

        updated = sqlite:changes()
    end

    local ok, tx_err = transaction("services/clans/maintenance.lua", tx_callback)

    if not ok then
        logs:write("error", string.format(
            "[services/clans/maintenance.lua] Списание содержания не выполнено. ошибка: %s",
                tostring(tx_error or tx_err)))
        return nil, tx_error or "clans.maintenance_failed"
    end

    logs:write("info", string.format(
        "[services/clans/maintenance.lua] Содержание кланов списано. процент: %d, кланов: %d",
            percent, updated))

    return updated
end

local exports = {}

exports.run = run
exports.next = next
exports.set_next = set_next

return exports