-- main/services/email/code/constants.lua
local constants = {}

constants.KEY_PREFIX = "email:code:"
constants.MAX_SCOPE_LENGTH = 32
constants.MAX_IDENTITY_LENGTH = 128
constants.DEFAULT_TTL = 900
constants.DEFAULT_MAX_ATTEMPTS = 5
constants.MAX_EMAIL_LENGTH = 254
constants.MIN_CODE_LENGTH = 4
constants.MAX_CODE_LENGTH = 32

return constants