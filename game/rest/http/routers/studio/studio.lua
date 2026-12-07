-- game/rest/http/routers/studio/studio.lua
local audio = require("rest.http.routers.studio.endpoints.audio")

local studio = function (app)
    local group = app:group("/studio")
    group:get("/audio/:id/:file", audio)
end

return studio