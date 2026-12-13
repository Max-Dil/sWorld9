-- game/services/bots/store/constants.lua
local constants = {
    thinking_valid = {
        [""] = true,
        low = true,
        medium = true,
        high = true
    },
    default_page = 1,
    default_limit = 50,
    max_limit = 100,
    max_query_length = 64,
    max_model_slug_length = 128,
    max_provider_length = 64,
    max_notes_length = 4000,
    max_modules_length = 4000,
    min_run_every = 1,
    max_run_every = 1000,
    max_status_length = 64,
    max_log_text_length = 6000,
    min_stage = 1,
    max_stage = 3,
    max_pending_length = 4194304
}

return constants