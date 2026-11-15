-- game/rest/ws/handlers/handlers.lua
local default_states = require("rest.ws.handlers.messages.default.states")
local user_spawn = require("rest.ws.handlers.messages.user.spawn")
local user_camera = require("rest.ws.handlers.messages.user.camera")
local user_get_data = require("rest.ws.handlers.messages.user.get_data")
local grid_cell_buy = require("rest.ws.handlers.messages.grid.cell.buy")
local grid_cell_price = require("rest.ws.handlers.messages.grid.cell.price")
local grid_destroy = require("rest.ws.handlers.messages.grid.destroy")
local grid_build_price = require("rest.ws.handlers.messages.grid.build.price")
local grid_build_upgrade = require("rest.ws.handlers.messages.grid.build.upgrade")
local grid_build_destroy = require("rest.ws.handlers.messages.grid.build.destroy")
local grid_unit_move = require("rest.ws.handlers.messages.grid.unit.move")
local grid_unit_split = require("rest.ws.handlers.messages.grid.unit.split")
local grid_unit_attack = require("rest.ws.handlers.messages.grid.unit.attack")
local admin_online = require("rest.ws.handlers.messages.admin.online")
local admin_kick = require("rest.ws.handlers.messages.admin.kick")
local admin_notify = require("rest.ws.handlers.messages.admin.notify")
local admin_login_as = require("rest.ws.handlers.messages.admin.login_as")
local admin_login_code = require("rest.ws.handlers.messages.admin.login_code")
local admin_lua_run = require("rest.ws.handlers.messages.admin.lua_run")
local admin_sql_run = require("rest.ws.handlers.messages.admin.sql_run")
local admin_scripts_list = require("rest.ws.handlers.messages.admin.scripts_list")
local admin_scripts_get = require("rest.ws.handlers.messages.admin.scripts_get")
local admin_scripts_save = require("rest.ws.handlers.messages.admin.scripts_save")
local admin_scripts_delete = require("rest.ws.handlers.messages.admin.scripts_delete")

local exports = {}

exports.default_states = default_states

exports.user_spawn = user_spawn
exports.user_camera = user_camera
exports.user_get_data = user_get_data

exports.grid_cell_buy = grid_cell_buy
exports.grid_cell_price = grid_cell_price
exports.grid_destroy = grid_destroy

exports.grid_build_price = grid_build_price
exports.grid_build_upgrade = grid_build_upgrade
exports.grid_build_destroy = grid_build_destroy

exports.grid_unit_move = grid_unit_move
exports.grid_unit_split = grid_unit_split
exports.grid_unit_attack = grid_unit_attack

exports.admin_online = admin_online
exports.admin_kick = admin_kick
exports.admin_notify = admin_notify
exports.admin_login_as = admin_login_as
exports.admin_login_code = admin_login_code
exports.admin_lua_run = admin_lua_run
exports.admin_sql_run = admin_sql_run
exports.admin_scripts_list = admin_scripts_list
exports.admin_scripts_get = admin_scripts_get
exports.admin_scripts_save = admin_scripts_save
exports.admin_scripts_delete = admin_scripts_delete

return exports