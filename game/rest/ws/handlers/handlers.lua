-- game/rest/ws/handlers/handlers.lua
local default_states = require("rest.ws.handlers.messages.default.states")
local user_spawn = require("rest.ws.handlers.messages.user.spawn")
local user_camera = require("rest.ws.handlers.messages.user.camera")
local user_get_data = require("rest.ws.handlers.messages.user.get_data")
local user_tutorial = require("rest.ws.handlers.messages.user.tutorial")
local grid_cell_buy = require("rest.ws.handlers.messages.grid.cell.buy")
local grid_cell_revolt = require("rest.ws.handlers.messages.grid.cell.revolt")
local grid_destroy = require("rest.ws.handlers.messages.grid.destroy")
local grid_build_buy = require("rest.ws.handlers.messages.grid.build.buy")
local grid_build_upgrade = require("rest.ws.handlers.messages.grid.build.upgrade")
local grid_build_upgrade_all = require("rest.ws.handlers.messages.grid.build.upgrade_all")
local grid_build_destroy = require("rest.ws.handlers.messages.grid.build.destroy")
local grid_unit_move = require("rest.ws.handlers.messages.grid.unit.move")
local grid_unit_split = require("rest.ws.handlers.messages.grid.unit.split")
local grid_unit_attack = require("rest.ws.handlers.messages.grid.unit.attack")
local grid_unit_buy = require("rest.ws.handlers.messages.grid.unit.buy")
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
local admin_studio_list = require("rest.ws.handlers.messages.admin.studio_list")
local admin_studio_get = require("rest.ws.handlers.messages.admin.studio_get")
local admin_studio_save = require("rest.ws.handlers.messages.admin.studio_save")
local admin_studio_delete = require("rest.ws.handlers.messages.admin.studio_delete")
local admin_studio_compile = require("rest.ws.handlers.messages.admin.studio_compile")
local admin_studio_steps = require("rest.ws.handlers.messages.admin.studio_steps")
local admin_bots_meta = require("rest.ws.handlers.messages.admin.bots_meta")
local admin_bots_list = require("rest.ws.handlers.messages.admin.bots_list")
local admin_bots_create = require("rest.ws.handlers.messages.admin.bots_create")
local admin_bots_update = require("rest.ws.handlers.messages.admin.bots_update")
local admin_bots_delete = require("rest.ws.handlers.messages.admin.bots_delete")
local admin_bots_run = require("rest.ws.handlers.messages.admin.bots_run")
local admin_bots_logs = require("rest.ws.handlers.messages.admin.bots_logs")
local admin_bot_actions = require("rest.ws.handlers.messages.admin.bot_actions")
local mail_list = require("rest.ws.handlers.messages.mail.list")
local mail_price = require("rest.ws.handlers.messages.mail.price")
local mail_send = require("rest.ws.handlers.messages.mail.send")
local mail_history = require("rest.ws.handlers.messages.mail.history")
local mail_read = require("rest.ws.handlers.messages.mail.read")
local mail_search = require("rest.ws.handlers.messages.mail.search")
local mail_edit = require("rest.ws.handlers.messages.mail.edit")
local mail_delete = require("rest.ws.handlers.messages.mail.delete")
local ai_create = require("rest.ws.handlers.messages.ai.create")
local ai_send = require("rest.ws.handlers.messages.ai.send")
local ai_cancel = require("rest.ws.handlers.messages.ai.cancel")
local ai_settings = require("rest.ws.handlers.messages.ai.settings")
local ai_model = require("rest.ws.handlers.messages.ai.model")
local chat_send = require("rest.ws.handlers.messages.chat.send")
local chat_history = require("rest.ws.handlers.messages.chat.history")
local vassal_list = require("rest.ws.handlers.messages.vassals.list")
local vassal_tax = require("rest.ws.handlers.messages.vassals.tax")
local market_instant_sell = require("rest.ws.handlers.messages.market.instant_sell")
local market_list = require("rest.ws.handlers.messages.market.list")
local market_my = require("rest.ws.handlers.messages.market.my")
local market_create = require("rest.ws.handlers.messages.market.create")
local market_cancel = require("rest.ws.handlers.messages.market.cancel")
local market_buy = require("rest.ws.handlers.messages.market.buy")
local pact_create = require("rest.ws.handlers.messages.pacts.create")
local pact_accept = require("rest.ws.handlers.messages.pacts.accept")
local pact_decline = require("rest.ws.handlers.messages.pacts.decline")
local pact_incoming = require("rest.ws.handlers.messages.pacts.incoming")
local pact_outgoing = require("rest.ws.handlers.messages.pacts.outgoing")
local pact_active = require("rest.ws.handlers.messages.pacts.active")
local pact_search = require("rest.ws.handlers.messages.pacts.search")
local clans_info = require("rest.ws.handlers.messages.clans.info")
local clans_list = require("rest.ws.handlers.messages.clans.list")
local clans_create = require("rest.ws.handlers.messages.clans.create")
local clans_join = require("rest.ws.handlers.messages.clans.join")
local clans_leave = require("rest.ws.handlers.messages.clans.leave")
local clans_kick = require("rest.ws.handlers.messages.clans.kick")
local clans_promote = require("rest.ws.handlers.messages.clans.promote")
local clans_demote = require("rest.ws.handlers.messages.clans.demote")
local clans_bans = require("rest.ws.handlers.messages.clans.bans")
local clans_unban = require("rest.ws.handlers.messages.clans.unban")
local clans_transfer = require("rest.ws.handlers.messages.clans.transfer")
local clans_dissolve = require("rest.ws.handlers.messages.clans.dissolve")
local clans_deposit = require("rest.ws.handlers.messages.clans.deposit")
local clans_chat_send = require("rest.ws.handlers.messages.clans.chat_send")
local clans_settings = require("rest.ws.handlers.messages.clans.settings")
local clans_invite_create = require("rest.ws.handlers.messages.clans.invite_create")
local clans_invite_list = require("rest.ws.handlers.messages.clans.invite_list")
local clans_invite_join = require("rest.ws.handlers.messages.clans.invite_join")
local quests_info = require("rest.ws.handlers.messages.quests.info")
local quests_claim = require("rest.ws.handlers.messages.quests.claim")
local quests_pixel = require("rest.ws.handlers.messages.quests.pixel")

local exports = {}

exports.default_states = default_states

exports.user_spawn = user_spawn
exports.user_camera = user_camera
exports.user_get_data = user_get_data
exports.user_tutorial = user_tutorial

exports.grid_cell_buy = grid_cell_buy
exports.grid_cell_revolt = grid_cell_revolt
exports.grid_destroy = grid_destroy

exports.grid_build_buy = grid_build_buy
exports.grid_build_upgrade = grid_build_upgrade
exports.grid_build_upgrade_all = grid_build_upgrade_all
exports.grid_build_destroy = grid_build_destroy

exports.grid_unit_move = grid_unit_move
exports.grid_unit_split = grid_unit_split
exports.grid_unit_attack = grid_unit_attack
exports.grid_unit_buy = grid_unit_buy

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

exports.admin_studio_list = admin_studio_list
exports.admin_studio_get = admin_studio_get
exports.admin_studio_save = admin_studio_save
exports.admin_studio_delete = admin_studio_delete
exports.admin_studio_compile = admin_studio_compile
exports.admin_studio_steps = admin_studio_steps

exports.admin_bots_meta = admin_bots_meta
exports.admin_bots_list = admin_bots_list
exports.admin_bots_create = admin_bots_create
exports.admin_bots_update = admin_bots_update
exports.admin_bots_delete = admin_bots_delete
exports.admin_bots_run = admin_bots_run
exports.admin_bots_logs = admin_bots_logs
exports.admin_bot_actions = admin_bot_actions

exports.mail_list = mail_list
exports.mail_price = mail_price
exports.mail_send = mail_send
exports.mail_history = mail_history
exports.mail_read = mail_read
exports.mail_search = mail_search
exports.mail_edit = mail_edit
exports.mail_delete = mail_delete

exports.ai_create = ai_create
exports.ai_send = ai_send
exports.ai_cancel = ai_cancel
exports.ai_settings = ai_settings
exports.ai_model = ai_model

exports.chat_send = chat_send
exports.chat_history = chat_history

exports.vassal_list = vassal_list
exports.vassal_tax = vassal_tax

exports.market_instant_sell = market_instant_sell
exports.market_list = market_list
exports.market_my = market_my
exports.market_create = market_create
exports.market_cancel = market_cancel
exports.market_buy = market_buy

exports.pact_create = pact_create
exports.pact_accept = pact_accept
exports.pact_decline = pact_decline
exports.pact_incoming = pact_incoming
exports.pact_outgoing = pact_outgoing
exports.pact_active = pact_active
exports.pact_search = pact_search

exports.clans_info = clans_info
exports.clans_list = clans_list
exports.clans_create = clans_create
exports.clans_join = clans_join
exports.clans_leave = clans_leave
exports.clans_kick = clans_kick
exports.clans_promote = clans_promote
exports.clans_demote = clans_demote
exports.clans_bans = clans_bans
exports.clans_unban = clans_unban
exports.clans_transfer = clans_transfer
exports.clans_dissolve = clans_dissolve
exports.clans_deposit = clans_deposit
exports.clans_chat_send = clans_chat_send
exports.clans_settings = clans_settings
exports.clans_invite_create = clans_invite_create
exports.clans_invite_list = clans_invite_list
exports.clans_invite_join = clans_invite_join

exports.quests_info = quests_info
exports.quests_claim = quests_claim
exports.quests_pixel = quests_pixel

return exports