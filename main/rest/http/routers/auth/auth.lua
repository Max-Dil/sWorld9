-- main/rest/http/routers/auth/auth.lua
local register = require("rest.http.routers.auth.endpoints.register")

local auth = function (app)
    local group = app:group("/auth")
    group:post("/register", register)
end

return auth