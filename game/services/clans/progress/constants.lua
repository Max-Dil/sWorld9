-- game/services/clans/progress/constants.lua
local clan_quests = require("states.clans.quests")

local exports = {}

exports.QUEST_ORDER = clan_quests.order
exports.REQUIREMENTS = clan_quests.requirements
exports.REWARDS = clan_quests.rewards

return exports