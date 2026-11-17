-- game/services/mail/cleanup.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local cleanup = function ()
    local res, err = sqlite:execute(
        "DELETE FROM messages WHERE expires_at < ?", os.time())

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/mail/cleanup.lua] Не удалось удалить просроченные сообщения. код: %s, ошибка: %s",
                tostring(res), tostring(err or sqlite:errmsg())))
        return nil, "mail.cleanup_failed"
    end

    local deleted = sqlite:changes()

    logs:write("info", string.format(
        "[services/mail/cleanup.lua] Удалено просроченных сообщений: %d",
            deleted))

    return deleted
end

return cleanup