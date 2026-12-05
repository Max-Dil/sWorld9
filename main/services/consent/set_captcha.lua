-- main/services/consent/set_captcha.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")
local record = require("services.consent.record")
local current_version = require("services.consent.current_version")

local set_captcha = function (user_id, enabled, ip, user_agent)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id == 0 then
        logs:write("warning",
            string.format("[main/services/consent/set_captcha.lua] user_id не является идентификатором аккаунта. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    if type(enabled) ~= "boolean" then
        logs:write("warning",
            string.format("[main/services/consent/set_captcha.lua] Флаг телеметрии не является логическим. user_id: %d, тип: %s",
                user_id, type(enabled)))
        return nil, "consent.telemetry_invalid"
    end

    local ok, err, state = postgres:query([[
        UPDATE users SET consent_captcha_telemetry = $2 WHERE id = $1
    ]], user_id, enabled)

    if not ok then
        logs:write("error",
            string.format("[main/services/consent/set_captcha.lua] Не удалось обновить флаг телеметрии. user_id: %d, error: %s, sqlstate: %s",
                user_id, tostring(err), tostring(state)))
        return nil, "consent.update_failed"
    end

    local kind = "captcha_telemetry_revoke"

    if enabled then
        kind = "captcha_telemetry"
    end

    local ok_record, record_err = record(user_id, current_version(), kind, ip, user_agent)
    if not ok_record then
        return nil, record_err
    end

    logs:write("info",
        string.format("[main/services/consent/set_captcha.lua] Согласие на телеметрию капчи обновлено. user_id: %d, enabled: %s",
            user_id, tostring(enabled)))

    return true
end

return set_captcha