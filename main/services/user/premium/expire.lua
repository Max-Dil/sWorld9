-- main/services/user/premium/expire.lua
local postgres = require("db.postgres.postgres")
local logs = require("luhtp.logs")

local expire = function ()
    local rows, err, state = postgres:query([[
        UPDATE users
        SET is_premium = FALSE,
            premium_until = NULL
        WHERE is_premium = TRUE
          AND premium_until IS NOT NULL
          AND premium_until <= now()
        RETURNING id
    ]])

    if not rows then
        logs:write("error",
            string.format("[main/services/user/premium/expire.lua] Ошибка снятия истёкшего премиума. error: %s, sqlstate: %s",
                tostring(err), tostring(state)))
        return nil, "user.premium_expire_failed"
    end

    local count = #rows

    if count == 0 then
        logs:write("info", "[main/services/user/premium/expire.lua] Истёкшего премиума нет")
        return count
    end

    logs:write("info",
        string.format("[main/services/user/premium/expire.lua] Истёкший премиум снят. игроков: %d",
            count))

    return count
end

return expire
