-- main/services/consent/record.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")

local record = function (user_id, policy_version, kind, ip, user_agent)
    if user_id ~= nil and (type(user_id) ~= "number" or user_id % 1 ~= 0) then
        logs:write("warning",
            string.format("[main/services/consent/record.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_not_number"
    end

    if type(policy_version) ~= "string" or policy_version == "" then
        logs:write("warning",
            string.format("[main/services/consent/record.lua] Не передана версия документа. user_id: %s",
                tostring(user_id)))
        return nil, "consent.version_required"
    end

    if type(kind) ~= "string" or kind == "" then
        logs:write("warning",
            string.format("[main/services/consent/record.lua] Не передан вид согласия. user_id: %s",
                tostring(user_id)))
        return nil, "consent.kind_required"
    end

    local ok, err, state = postgres:query([[
        INSERT INTO consents (user_id, policy_version, kind, ip, user_agent)
        VALUES ($1, $2, $3, $4, $5)
    ]], user_id, policy_version, kind, ip, user_agent)

    if not ok then
        logs:write("error",
            string.format("[main/services/consent/record.lua] Не удалось записать согласие. user_id: %s, kind: %s, error: %s, sqlstate: %s",
                tostring(user_id), kind, tostring(err), tostring(state)))
        return nil, "consent.record_failed"
    end

    logs:write("info",
        string.format("[main/services/consent/record.lua] Согласие зафиксировано. user_id: %s, version: %s, kind: %s",
            tostring(user_id), policy_version, kind))

    return true
end

return record