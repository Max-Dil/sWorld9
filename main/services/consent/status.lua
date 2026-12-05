-- main/services/consent/status.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")
local current_version = require("services.consent.current_version")

local status = function (user_id)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[main/services/consent/status.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    local version = current_version()

    if user_id == 0 then
        return {
            version = version,
            required = false,
            captcha_telemetry = false,
            guest = true
        }
    end

    local row, err, state = postgres:query_one([[
        SELECT consent_policy_version, consent_captcha_telemetry FROM users WHERE id = $1
    ]], user_id)

    if not row then
        if err or state then
            logs:write("error",
                string.format("[main/services/consent/status.lua] Ошибка запроса согласия. user_id: %d, error: %s, sqlstate: %s",
                    user_id, tostring(err), tostring(state)))
            return nil, "consent.status_failed"
        end

        logs:write("warning",
            string.format("[main/services/consent/status.lua] Пользователь не найден. user_id: %d", user_id))
        return nil, "user.not_found"
    end

    return {
        version = version,
        required = row.consent_policy_version ~= version,
        captcha_telemetry = row.consent_captcha_telemetry == true,
        guest = false
    }
end

return status