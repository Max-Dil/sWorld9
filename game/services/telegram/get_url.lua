-- game/services/telegram/get_url.lua
local config = require("libs.config")

local get_url = function ()
    local url = config.get("TELEGRAM_URL")

    if type(url) ~= "string" or url == "" then
        return nil
    end

    return url
end

return get_url