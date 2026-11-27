-- states/ai/provider.lua
local type_id = require("states.ai.type_id")

local exports = {}

exports[type_id.deepseek_v4_1_flash] = { provider = "wellflow", model = "deepseek-v4.1-flash" }
exports[type_id.minimax_m3] = { provider = "wellflow", model = "minimax-m3" }
exports[type_id.gpt_5_6_luna] = { provider = "wellflow", model = "gpt-5.6-luna" }
exports[type_id.claude_haiku_4_5] = { provider = "wellflow", model = "claude-haiku-4.5" }
exports[type_id.deepseek_v4_pro] = { provider = "wellflow", model = "deepseek-v4-pro" }
exports[type_id.hy4_preview] = { provider = "wellflow", model = "hy4-preview" }
exports[type_id.gpt_6_1_terra] = { provider = "wellflow", model = "gpt-6.1-terra" }

return exports