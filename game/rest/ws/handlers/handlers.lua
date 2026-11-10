-- game/rest/ws/handlers/handlers.lua
local default_states = require("rest.ws.handlers.messages.default.states")
local user_spawn = require("rest.ws.handlers.messages.user.spawn")
local user_camera = require("rest.ws.handlers.messages.user.camera")
local user_get_data = require("rest.ws.handlers.messages.user.get_data")

local exports = {}

exports.default_states = default_states

exports.user_spawn = user_spawn
exports.user_camera = user_camera
exports.user_get_data = user_get_data

return exports