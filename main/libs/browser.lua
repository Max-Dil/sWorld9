-- main/libs/browser.lua
local s_lower = string.lower
local s_find = string.find

local MIN_LENGTH = 20
local MAX_LENGTH = 512

local BLOCKED = {
    ["curl/"] = true,
    ["wget"] = true,
    ["python"] = true,
    ["java/"] = true,
    ["go-http-client"] = true,
    ["apache-httpclient"] = true,
    ["okhttp"] = true,
    ["libwww"] = true,
    ["scrapy"] = true,
    ["postman"] = true,
    ["insomnia"] = true,
    ["axios"] = true,
    ["node-fetch"] = true,
    ["undici"] = true,
    ["guzzle"] = true,
    ["httpclient"] = true
}

local check = function (headers)
    if type(headers) ~= "table" then
        return nil, "browser.headers_missing"
    end

    local user_agent = headers["user-agent"]

    if type(user_agent) ~= "string" or user_agent == "" then
        return nil, "browser.user_agent_missing"
    end

    local length = #user_agent

    if length < MIN_LENGTH then
        return nil, "browser.user_agent_short"
    end

    if length > MAX_LENGTH then
        return nil, "browser.user_agent_long"
    end

    if not s_find(user_agent, "Mozilla/5.0", 1, true) then
        return nil, "browser.user_agent_invalid"
    end

    local lowered = s_lower(user_agent)

    for pattern in pairs(BLOCKED) do
        if s_find(lowered, pattern, 1, true) then
            return nil, "browser.user_agent_bot"
        end
    end

    local upgrade = headers["upgrade"]
    if not (type(upgrade) == "string" and s_lower(upgrade) == "websocket") then
        local accept = headers["accept"]
        if type(accept) ~= "string" or accept == "" or #accept > MAX_LENGTH then
            return nil, "browser.accept_missing"
        end
    end

    return true
end

return check