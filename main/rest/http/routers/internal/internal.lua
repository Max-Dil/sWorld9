-- main/rest/http/routers/internal/internal.lua
local liders_report = require("rest.http.routers.internal.endpoints.liders_report")

local internal = function (app)
    local group = app:group("/internal")
    group:post("/liders/report", liders_report)
end

return internal