-- main/services/logs/cleanup.lua
local config = require("libs.config")
local retention = require("config.retention")
local logs = require("luhtp.logs")

local cleanup = function ()
    local days = retention.log_retention_days
    local dir = config.get("LOG_DIR") or "logs"

    if package.config:sub(1, 1) ~= "/" then
        logs:write("warning",
            "[main/services/logs/cleanup.lua] Автоматическое удаление журналов по сроку доступно только в POSIX-окружении, на текущей платформе пропущено")
        return { skipped = true }
    end

    local command = string.format("find %s -maxdepth 1 -type f -name '*.bak.log' -mtime +%d -delete", dir, days)
    local result = os.execute(command)

    if result ~= 0 and result ~= true then
        logs:write("error",
            string.format("[main/services/logs/cleanup.lua] Не удалось удалить старые журналы. код: %s, порог: %d дней",
                tostring(result), days))
        return nil, "logs.cleanup_failed"
    end

    logs:write("info",
        string.format("[main/services/logs/cleanup.lua] Старые журналы удалены. порог хранения: %d дней", days))

    return { deleted = true }
end

return cleanup