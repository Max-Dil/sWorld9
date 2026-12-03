-- game/services/ai/llm/constants.lua
return {
    thinking_valid = {
        low = true,
        medium = true,
        high = true
    },
    thinking_budgets = {
        low = 2048,
        medium = 8192,
        high = 16384
    },
    anthropic_version = "2023-06-01",
    anthropic_thinking_extra_tokens = 4096,
    default_timeout = 120,
    min_timeout = 5,
    max_timeout = 600,
    max_body_bytes = 4194304,
    error_snippet_length = 300
}