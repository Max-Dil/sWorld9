-- main/rest/http/routers/internal/internal.lua
local liders_report = require("rest.http.routers.internal.endpoints.liders_report")
local server_info = require("rest.http.routers.internal.endpoints.server_info")

local internal = function (app)
    local group = app:group("/internal")
    group:post("/liders/report", liders_report)
    group:get("/server/:id", server_info)
end

return internal