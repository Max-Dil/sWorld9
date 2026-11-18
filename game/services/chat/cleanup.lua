-- game/services/chat/cleanup.lua
local logs = require("luhtp.logs")
local config = require("libs.config")
local sqlite = require("db.sqlite.sqlite")
local constants = require("services.chat.constants")

local get_retention = function ()
    local retention = config.get_number("CHAT_RETENTION_HOURS") or constants.DEFAULT_RETENTION

    if type(retention) ~= "number" or retention < 1 or retention > constants.MAX_RETENTION then
        retention = constants.DEFAULT_RETENTION
    end

    return retention
end

local cleanup = function ()
    local since = os.time() - get_retention() * 3600

    local res, err = sqlite:execute(
        "DELETE FROM chat_messages WHERE created_at < ?", since)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/chat/cleanup.lua] Не удалось удалить старые сообщения. код: %s, ошибка: %s",
                tostring(res), tostring(err or sqlite:errmsg())))
        return nil, "chat.cleanup_failed"
    end

    local deleted = sqlite:changes()

    logs:write("info", string.format(
        "[services/chat/cleanup.lua] Удалено старых сообщений: %d",
            deleted))

    return deleted
end

return cleanup