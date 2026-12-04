-- game/services/mail/insert/push_mail_new.lua
local messages = require("rest.ws.modules.messages")

local push_mail_new = function (user_id, payload)
    messages.send(user_id, {
        type = "mail_new",
        data = payload
    })
end

return push_mail_new