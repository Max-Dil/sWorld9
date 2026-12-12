-- main/config/retention.lua
local exports = {
    log_retention_days = 90,
    backup_retention_days = 30,
    inactive_account_days = 40,
    email_code_ttl_sec = 900,
    captcha_token_ttl_sec = 300,
    chat_message_retention_days = 1
}

return exports