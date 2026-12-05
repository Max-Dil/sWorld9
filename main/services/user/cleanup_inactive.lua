-- main/services/user/cleanup_inactive.lua
local postgres = require("db.postgres.postgres")
local config = require("libs.config")
local retention = require("config.retention")
local logs = require("luhtp.logs")
local user_remove = require("services.user.remove")

local cleanup = function ()
    local inactive_days = retention.inactive_account_days
    local batch_size = config.get_number("CLEANUP_BATCH_SIZE") or 100

    local rows, err, state = postgres:query([[
        SELECT id FROM users
        WHERE last_login IS NOT NULL
          AND last_login < now() - ($1 || ' days')::interval
          AND is_admin = false
        ORDER BY last_login ASC
        LIMIT $2
    ]], inactive_days, batch_size)

    if not rows then
        logs:write("error",
            string.format("[main/services/user/cleanup_inactive.lua] Ошибка поиска неактивных пользователей. error: %s, sqlstate: %s",
                tostring(err), tostring(state)))
        return nil, "cleanup.query_failed"
    end

    if #rows == 0 then
        logs:write("info", "[main/services/user/cleanup_inactive.lua] Неактивных пользователей не найдено")
        return { deleted = 0, errors = 0 }
    end

    local deleted = 0
    local errors = 0

    for _, row in ipairs(rows) do
        local ok, remove_err = user_remove(row.id)
        if not ok then
            errors = errors + 1
            logs:write("warning",
                string.format("[main/services/user/cleanup_inactive.lua] Не удалось удалить пользователя. user_id: %d, error: %s",
                    row.id, tostring(remove_err)))
        else
            deleted = deleted + 1
        end
    end

    logs:write("info",
        string.format("[main/services/user/cleanup_inactive.lua] Очистка завершена. найдено: %d, удалено: %d, ошибок: %d",
            #rows, deleted, errors))

    return { deleted = deleted, errors = errors }
end

return cleanup