-- states/ai/models.lua
local type_id = require("states.ai.type_id")

local exports = {}

exports[type_id.deepseek_v4_1_flash] = "DeepSeek V4.1 Flash"
exports[type_id.minimax_m3] = "MiniMax M3"
exports[type_id.gpt_5_6_luna] = "GPT-5.6 Luna"
exports[type_id.claude_haiku_4_5] = "Claude Haiku 4.5"
exports[type_id.deepseek_v4_pro] = "DeepSeek V4 Pro"
exports[type_id.hy4_preview] = "HY4 Preview"
exports[type_id.gpt_6_1_terra] = "GPT-6.1 Terra"

return exports