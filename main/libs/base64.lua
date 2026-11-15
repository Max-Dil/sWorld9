-- main/libs/base64.lua
local bit = require("bit")
local ffi = require("ffi")

local string_byte = string.byte
local math_floor = math.floor

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local B64_BYTES = ffi.new("const uint8_t[65]", B64)

local B64_LOOKUP = ffi.new("int8_t[256]")
for i = 0, 255 do B64_LOOKUP[i] = -1 end
for i = 1, #B64 do
    B64_LOOKUP[string_byte(B64, i)] = i - 1
end

local BUF_SIZE = 512
local raw_buf = ffi.new("uint8_t[?]", BUF_SIZE)

local function b64_encode(data)
    local n = #data
    local out_len = math_floor((n + 2) / 3) * 4
    if out_len > BUF_SIZE then
        BUF_SIZE = out_len
        raw_buf = ffi.new("uint8_t[?]", out_len)
    end

    local src = ffi.cast("const uint8_t*", data)
    local dst = raw_buf
    local i, j = 0, 0

    while i < n - 2 do
        local b1, b2, b3 = src[i], src[i + 1], src[i + 2]
        dst[j] = B64_BYTES[bit.rshift(b1, 2)]
        dst[j + 1] = B64_BYTES[bit.bor(bit.lshift(bit.band(b1, 3), 4), bit.rshift(b2, 4))]
        dst[j + 2] = B64_BYTES[bit.bor(bit.lshift(bit.band(b2, 15), 2), bit.rshift(b3, 6))]
        dst[j + 3] = B64_BYTES[bit.band(b3, 63)]
        i = i + 3
        j = j + 4
    end

    local rem = n - i
    if rem == 1 then
        local b1 = src[i]
        dst[j] = B64_BYTES[bit.rshift(b1, 2)]
        dst[j + 1] = B64_BYTES[bit.lshift(bit.band(b1, 3), 4)]
        j = j + 2
    elseif rem == 2 then
        local b1, b2 = src[i], src[i + 1]
        dst[j] = B64_BYTES[bit.rshift(b1, 2)]
        dst[j + 1] = B64_BYTES[bit.bor(bit.lshift(bit.band(b1, 3), 4), bit.rshift(b2, 4))]
        dst[j + 2] = B64_BYTES[bit.lshift(bit.band(b2, 15), 2)]
        j = j + 3
    end

    return ffi.string(dst, j)
end

local function b64_decode(s)
    local n = #s
    if n == 0 then return "" end

    local out_len = math_floor((n + 3) / 4) * 3
    if out_len > BUF_SIZE then
        BUF_SIZE = out_len
        raw_buf = ffi.new("uint8_t[?]", out_len)
    end

    local src = ffi.cast("const uint8_t*", s)
    local dst = raw_buf
    local i, j = 0, 0

    while i < n do
        local c1 = B64_LOOKUP[src[i]]
        local c2 = (i + 1 < n) and B64_LOOKUP[src[i + 1]] or -1
        local c3 = (i + 2 < n) and B64_LOOKUP[src[i + 2]] or -1
        local c4 = (i + 3 < n) and B64_LOOKUP[src[i + 3]] or -1

        if c1 < 0 or c2 < 0 then break end

        dst[j] = bit.bor(bit.lshift(c1, 2), bit.rshift(c2, 4))
        j = j + 1

        if c3 >= 0 then
            dst[j] = bit.bor(bit.lshift(bit.band(c2, 15), 4), bit.rshift(c3, 2))
            j = j + 1
            if c4 >= 0 then
                dst[j] = bit.bor(bit.lshift(bit.band(c3, 3), 6), c4)
                j = j + 1
            end
        end

        i = i + 4
    end

    return ffi.string(dst, j)
end

local exports = {}

exports.encode = b64_encode
exports.decode = b64_decode

return exports