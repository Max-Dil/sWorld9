-- main/services/consent/record_cookie.lua
local logs = require("luhtp.logs")
local record = require("services.consent.record")
local current_version = require("services.consent.current_version")

local record_cookie = function (user_id, ip, user_agent)
    if user_id ~= nil and (type(user_id) ~= "number" or user_id % 1 ~= 0) then
        logs:write("warning",
            string.format("[main/services/consent/record_cookie.lua] user_id не является целым числом. user_id: %s",
                tostring(user_id)))
        return nil, "user.id_not_number"
    end

    local ok, err = record(user_id, current_version(), "cookie", ip, user_agent)
    if not ok then
        return nil, err
    end

    logs:write("info",
        string.format("[main/services/consent/record_cookie.lua] Принятие cookie зафиксировано. user_id: %s",
            tostring(user_id)))

    return true
end

return record_cookie