-- states/ai/price.lua
local type_id = require("states.ai.type_id")

local exports = {}

exports[type_id.deepseek_v4_1_flash] = { request = 4, input = 0.5, output = 1.6 }
exports[type_id.minimax_m3] = { request = 3, input = 0.4, output = 1.3 }
exports[type_id.gpt_5_6_luna] = { request = 1, input = 0.8, output = 3.7 }
exports[type_id.claude_haiku_4_5] = { request = 3, input = 0.6, output = 2.2 }
exports[type_id.deepseek_v4_pro] = { request = 5, input = 1.7, output = 5.0 }
exports[type_id.hy4_preview] = { request = 5, input = 1.8, output = 5.1 }
exports[type_id.gpt_6_1_terra] = { request = 5, input = 1.5, output = 7.5 }

return exports