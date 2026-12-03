-- main/services/email/send/constants.lua
local constants = {}

constants.DEFAULT_TIMEOUT_MS = 5000
constants.MAX_RECIPIENT_LENGTH = 254
constants.MAX_SUBJECT_LENGTH = 200
constants.MAX_MESSAGE_LENGTH = 4000
constants.MAX_RESPONSE_BYTES = 8192

return constants