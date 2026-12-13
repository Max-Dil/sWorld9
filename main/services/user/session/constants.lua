-- main/services/user/session/constants.lua
local constants = {}

constants.COOKIE_NAME = "auth_token"
constants.COOKIE_MAX_AGE = 259200
constants.DEFAULT_TTL = 259200
constants.ERROR_CODE = "session.not_configured"

return constants