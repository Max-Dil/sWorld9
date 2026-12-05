-- main/rest/http/routers/consent/consent.lua
local cookie = require("rest.http.routers.consent.endpoints.cookie")
local status = require("rest.http.routers.consent.endpoints.status")
local accept = require("rest.http.routers.consent.endpoints.accept")

local consent = function (app)
    local group = app:group("/consent")
    group:post("/cookie", cookie)
    group:get("/status", status)
    group:post("/accept", accept)
end

return consent