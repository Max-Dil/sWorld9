-- main/services/user/constants.lua
local constants = {}

constants.GUEST_USER_ID = 0
constants.GUEST_USERNAME = "Guest"

constants.validation_codes = {
    ["user.nickname.not.string"] = true,
    ["user.nickname.length"] = true,
    ["user.nickname.format"] = true,
    ["user.nickname_bot_suffix"] = true,
    ["user.password.not_string"] = true,
    ["user.password.min.length"] = true,
    ["user.password.max.length"] = true
}

return constants