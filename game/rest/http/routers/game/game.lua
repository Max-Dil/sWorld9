-- game/rest/http/routers/game/game.lua
local connect = require("rest.http.routers.game.endpoints.connect")

local game = function (app)
    local group = app:group("/game")
    group:get("/connect", connect)
end

return game