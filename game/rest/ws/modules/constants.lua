-- game/rest/ws/modules/constants.lua
local config = require("libs.config")

local constants = {}

constants.CHUNK_SIZE = 64
constants.PIXEL_SIZE = 15
constants.SERVER_ID = config.get_number("SERVER_ID")

constants.user_get_data = {type = "user_get_data"}
constants.quests_update = {type = "quests_update"}

return constants