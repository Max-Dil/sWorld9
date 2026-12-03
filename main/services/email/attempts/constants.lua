-- main/services/email/attempts/constants.lua
local email_constants = require("services.email.constants")

local constants = {}

constants.KEY_PREFIX = "email:attempt:"
constants.MAX_SCOPE_LENGTH = 32
constants.MAX_IDENTITY_LENGTH = 128
constants.HIT_SCRIPT = email_constants.INCR_SCRIPT

return constants