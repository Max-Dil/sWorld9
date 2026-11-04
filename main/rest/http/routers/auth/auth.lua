-- main/rest/http/routers/auth/auth.lua
local register = require("rest.http.routers.auth.endpoints.register")
local login = require("rest.http.routers.auth.endpoints.login")

local auth = function (app)
    local group = app:group("/auth")
    group:post("/register", register)
    group:post("/login", login)
end

return auth