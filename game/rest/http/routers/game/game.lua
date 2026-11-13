-- game/rest/http/routers/game/game.lua
local connect = require("rest.http.routers.game.endpoints.connect")
local online = require("rest.http.routers.game.endpoints.online")

local game = function (app)
    local group = app:group("/game")
    group:get("/connect", connect)
    group:get("/online", online)
end

return game