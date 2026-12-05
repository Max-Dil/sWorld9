-- game/services/chat/cleanup.lua
local logs = require("luhtp.logs")
local retention = require("config.retention")
local sqlite = require("db.sqlite.sqlite")

local get_retention = function ()
    local hours = retention.chat_message_retention_days * 24

    if type(hours) ~= "number" or hours < 1 then
        return 24
    end

    return hours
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