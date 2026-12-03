-- main/services/user/session/constants.lua
local constants = {}

constants.COOKIE_NAME = "auth_token"
constants.COOKIE_MAX_AGE = 86400
constants.DEFAULT_TTL = 86400
constants.ERROR_CODE = "session.not_configured"

return constants