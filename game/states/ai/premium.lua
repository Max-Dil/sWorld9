-- states/ai/premium.lua
local type_id = require("states.ai.type_id")

local exports = {}

exports[type_id.claude_haiku_4_5] = true
exports[type_id.deepseek_v4_pro] = true
exports[type_id.hy4_preview] = true
exports[type_id.gpt_6_1_terra] = true

return exports