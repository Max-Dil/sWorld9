-- main/libs/scram_pbkdf2.lua
local ffi = require("ffi")

ffi.cdef[[
    void scram_pbkdf2(const char *password, size_t password_len,
                      const char *salt, size_t salt_len,
                      uint32_t iterations, uint8_t output[32]);
]]
local libscram = ffi.load("./bin/libscram_pbkdf2.so")

local scram_pbkdf2 = function(password, salt, iterations)
    local out_buf = ffi.new("uint8_t[32]")
    libscram.scram_pbkdf2(password, #password, salt, #salt, iterations, out_buf)
    return ffi.string(out_buf, 32)
end

return scram_pbkdf2