-- main/services/user/constants.lua
local constants = {}

constants.GUEST_USER_ID = 0
constants.GUEST_USERNAME = "Guest"
constants.HASH_ITERATIONS = 6767

constants.PREMIUM_MIN_MONTHS = 1
constants.PREMIUM_MAX_MONTHS = 24

constants.SORT_COLUMNS = {
    id = "id",
    username = "username",
    created_at = "created_at"
}

constants.validation_codes = {
    ["user.nickname_not_string"] = true,
    ["user.nickname_length"] = true,
    ["user.nickname_bot_suffix"] = true,
    ["user.nickname_format"] = true,
    ["user.password_not_string"] = true,
    ["user.password_min_length"] = true,
    ["user.password_max_length"] = true,
    ["consent.telemetry_required"] = true,
    ["user.age_confirm_required"] = true,
    ["user.age_too_young"] = true
}

return constants