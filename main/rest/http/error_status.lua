-- main/rest/http/error_status.lua
local error_status = {
    captcha_guard = {
        ["captcha.required"] = 403,
        ["captcha.invalid"] = 403,
        ["captcha.unavailable"] = 503
    },
    password_reset_request = {
        ["auth.login_password_required"] = 400,
        ["auth.reset_limit"] = 429,
        ["common.redis_error"] = 500
    },
    password_reset_verify = {
        ["email.code_invalid"] = 400,
        ["email.code_required"] = 400,
        ["email.code_expired"] = 400,
        ["email.too_many_attempts"] = 429,
        ["email.ticket_invalid"] = 400,
        ["email.store_failed"] = 500,
        ["common.redis_error"] = 500
    },
    password_reset_confirm = {
        ["email.ticket_invalid"] = 400,
        ["user.password_not_string"] = 400,
        ["user.password_min_length"] = 400,
        ["user.password_max_length"] = 400,
        ["user.password_hash_failed"] = 500,
        ["user.password_update_failed"] = 500,
        ["user.not_found"] = 400,
        ["email.store_failed"] = 500,
        ["common.redis_error"] = 500
    },
    email_bind_request = {
        ["user.email_not_string"] = 400,
        ["user.email_required"] = 400,
        ["user.email_too_long"] = 400,
        ["user.email_invalid"] = 400,
        ["email.bind_limit"] = 429,
        ["email.not_configured"] = 503,
        ["email.send_failed"] = 502,
        ["email.store_failed"] = 500,
        ["common.redis_error"] = 500
    },
    email_bind_confirm = {
        ["email.code_required"] = 400,
        ["email.code_invalid"] = 400,
        ["email.code_expired"] = 400,
        ["email.too_many_attempts"] = 429,
        ["user.email_taken"] = 409,
        ["user.email_update_failed"] = 500,
        ["user.not_found"] = 400,
        ["email.store_failed"] = 500,
        ["common.redis_error"] = 500
    }
}

return error_status