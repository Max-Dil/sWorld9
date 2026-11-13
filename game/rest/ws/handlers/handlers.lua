-- game/rest/ws/handlers/handlers.lua
local default_states = require("rest.ws.handlers.messages.default.states")
local user_spawn = require("rest.ws.handlers.messages.user.spawn")
local user_camera = require("rest.ws.handlers.messages.user.camera")
local user_get_data = require("rest.ws.handlers.messages.user.get_data")
local grid_cell_buy = require("rest.ws.handlers.messages.grid.cell.buy")
local grid_cell_price = require("rest.ws.handlers.messages.grid.cell.price")
local grid_unit_move = require("rest.ws.handlers.messages.grid.unit.move")
local grid_unit_split = require("rest.ws.handlers.messages.grid.unit.split")
local grid_unit_attack = require("rest.ws.handlers.messages.grid.unit.attack")
local admin_online = require("rest.ws.handlers.messages.admin.online")
local admin_kick = require("rest.ws.handlers.messages.admin.kick")
local admin_notify = require("rest.ws.handlers.messages.admin.notify")
local admin_login_as = require("rest.ws.handlers.messages.admin.login_as")
local admin_login_code = require("rest.ws.handlers.messages.admin.login_code")

local exports = {}

exports.default_states = default_states

exports.user_spawn = user_spawn
exports.user_camera = user_camera
exports.user_get_data = user_get_data

exports.grid_cell_buy = grid_cell_buy
exports.grid_cell_price = grid_cell_price

exports.grid_unit_move = grid_unit_move
exports.grid_unit_split = grid_unit_split
exports.grid_unit_attack = grid_unit_attack

exports.admin_online = admin_online
exports.admin_kick = admin_kick
exports.admin_notify = admin_notify
exports.admin_login_as = admin_login_as
exports.admin_login_code = admin_login_code

return exports