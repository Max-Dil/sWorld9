-- main/services/consent/accept_terms.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")
local record = require("services.consent.record")
local current_version = require("services.consent.current_version")

local accept_terms = function (user_id, ip, user_agent)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 or user_id == 0 then
        logs:write("warning",
            string.format("[main/services/consent/accept_terms.lua] user_id не является идентификатором аккаунта. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    local version = current_version()

    local ok_record, record_err = record(user_id, version, "terms", ip, user_agent)
    if not ok_record then
        return nil, record_err
    end

    local ok, err, state = postgres:query([[
        UPDATE users
        SET consent_policy_version = $2, consent_at = now()
        WHERE id = $1
    ]], user_id, version)

    if not ok then
        logs:write("error",
            string.format("[main/services/consent/accept_terms.lua] Не удалось обновить профиль согласия. user_id: %d, error: %s, sqlstate: %s",
                user_id, tostring(err), tostring(state)))
        return nil, "consent.update_failed"
    end

    logs:write("info",
        string.format("[main/services/consent/accept_terms.lua] Согласие с условиями принято. user_id: %d, version: %s",
            user_id, version))

    return true
end

return accept_terms