-- game/libs/luaser.lua
local ffi = require("ffi")
local bit = require("bit")

assert(ffi.abi("le"), "luaser: little-endian platform required")

local type, next, error, tostring, tonumber, setmetatable =
    type, next, error, tostring, tonumber, setmetatable
local floor = math.floor
local tobit, band, rshift = bit.tobit, bit.band, bit.rshift
local ffi_copy, ffi_string, ffi_cast, ffi_new, ffi_typeof, ffi_sizeof =
    ffi.copy, ffi.string, ffi.cast, ffi.new, ffi.typeof, ffi.sizeof

local ok_tn, table_new = pcall(require, "table.new")
if not ok_tn then table_new = function() return {} end end

local CU8P           = ffi_typeof("const uint8_t*")
local I16P           = ffi_typeof("int16_t*")
local I32P           = ffi_typeof("int32_t*")
local F64P           = ffi_typeof("double*")
local I64P           = ffi_typeof("int64_t*")
local U64P           = ffi_typeof("uint64_t*")
local CT_I64         = ffi_typeof("int64_t")
local CT_U64         = ffi_typeof("uint64_t")
local CT_VIEW        = ffi_typeof("struct { const void *p; size_t n; uint8_t k; }")

local MAXSAFE_I      = 9007199254740992LL
local MAXSAFE_U      = 9007199254740992ULL

local KIND_ID        = { u8 = 0, i8 = 1, u16 = 2, i16 = 3, u32 = 4, i32 = 5, f32 = 6, f64 = 7, i64 = 8, u64 = 9 }
local KIND_NAME      = {
    [0] = "uint8_t",
    "int8_t",
    "uint16_t",
    "int16_t",
    "uint32_t",
    "int32_t",
    "float",
    "double",
    "int64_t",
    "uint64_t"
}
local KSIZE          = { [0] = 1, 1, 2, 2, 4, 4, 4, 8, 8, 8 }
local KIND_BY_CNAME  = {
    ["unsigned char"] = 0,
    ["char"] = 1,
    ["signed char"] = 1,
    ["unsigned short"] = 2,
    ["short"] = 3,
    ["unsigned int"] = 4,
    ["int"] = 5,
    ["float"] = 6,
    ["double"] = 7,
    ["int64_t"] = 8,
    ["uint64_t"] = 9,
    ["long long"] = 8,
    ["unsigned long long"] = 9,
}
local VLA_CT, PTR_CT = {}, {}
for k = 0, 9 do
    VLA_CT[k] = ffi_typeof(KIND_NAME[k] .. "[?]")
    PTR_CT[k] = ffi_typeof(KIND_NAME[k] .. "*")
end

local kind_cache = {}
local function kind_of_ctype(ct)
    local name = tostring(ct)
    local k = kind_cache[name]
    if k == nil then
        local elem = name:match("^ctype<(.-)%s*%[[%d%?]*%]>$")
        k = elem and KIND_BY_CNAME[elem] or false
        kind_cache[name] = k
    end
    return k
end

local EOF_MSG = "luaser: unexpected end of data"

local function new(opts)
    opts               = opts or {}
    local use_dict     = opts.dict ~= false
    local max_depth    = opts.max_depth or 256
    local cdata_arrays = opts.cdata_arrays and true or false
    local cap          = opts.buffer_size or 65536
    if cap < 64 then cap = 64 end

    local buf = ffi_new("uint8_t[?]", cap)
    local pos = 0
    local seen, nseen = nil, 0

    local function grow(need)
        local ncap = cap * 2
        while ncap < need do ncap = ncap * 2 end
        local nbuf = ffi_new("uint8_t[?]", ncap)
        ffi_copy(nbuf, buf, pos)
        buf, cap = nbuf, ncap
    end

    local function put_varint(v)
        while v >= 128 do
            buf[pos] = band(v, 127) + 128
            pos = pos + 1
            v = rshift(v, 7)
        end
        buf[pos] = v
        pos = pos + 1
    end

    local function enc_num(v)
        if pos + 9 > cap then grow(pos + 9) end
        local i = tobit(v)
        if i == v and (i ~= 0 or 1 / v > 0) then
            if i >= -64 and i <= 63 then
                buf[pos] = i + 192
                pos = pos + 1
            elseif i >= -128 and i <= 127 then
                buf[pos] = 0x04; buf[pos + 1] = band(i, 255)
                pos = pos + 2
            elseif i >= -32768 and i <= 32767 then
                buf[pos] = 0x05
                ffi_cast(I16P, buf + pos + 1)[0] = i
                pos = pos + 3
            else
                buf[pos] = 0x06
                ffi_cast(I32P, buf + pos + 1)[0] = i
                pos = pos + 5
            end
        else
            buf[pos] = 0x07
            ffi_cast(F64P, buf + pos + 1)[0] = v
            pos = pos + 9
        end
    end

    local function enc_str(s)
        local n = #s
        if seen and n >= 3 and n <= 64 then
            local id = seen[s]
            if id then
                if pos + 6 > cap then grow(pos + 6) end
                buf[pos] = 0x0F
                pos = pos + 1
                put_varint(id)
                return
            end
            seen[s] = nseen
            nseen = nseen + 1
        end
        if pos + 6 + n > cap then grow(pos + 6 + n) end
        if n < 32 then
            buf[pos] = 0x20 + n
            pos = pos + 1
        else
            buf[pos] = 0x0A
            pos = pos + 1
            put_varint(n)
        end
        ffi_copy(buf + pos, s, n)
        pos = pos + n
    end

    local function put_typed(kind, ptr, count)
        local bytes = count * KSIZE[kind]
        if pos + bytes + 12 > cap then grow(pos + bytes + 12) end
        buf[pos] = 0x0E
        buf[pos + 1] = kind
        pos = pos + 2
        put_varint(count)
        ffi_copy(buf + pos, ptr, bytes)
        pos = pos + bytes
    end

    local function enc_cdata(v)
        local ct = ffi_typeof(v)
        if ct == CT_I64 then
            if v >= -MAXSAFE_I and v <= MAXSAFE_I then return enc_num(tonumber(v)) end
            if pos + 9 > cap then grow(pos + 9) end
            buf[pos] = 0x08
            ffi_cast(I64P, buf + pos + 1)[0] = v
            pos = pos + 9
        elseif ct == CT_U64 then
            if v <= MAXSAFE_U then return enc_num(tonumber(v)) end
            if pos + 9 > cap then grow(pos + 9) end
            buf[pos] = 0x09
            ffi_cast(U64P, buf + pos + 1)[0] = v
            pos = pos + 9
        elseif ct == CT_VIEW then
            return put_typed(v.k, v.p, tonumber(v.n))
        else
            local kind = kind_of_ctype(ct)
            if kind then
                return put_typed(kind, v, ffi_sizeof(v) / KSIZE[kind])
            end
            local n = tonumber(v)
            if n then return enc_num(n) end
            error("luaser: unsupported cdata type: " .. tostring(ct) ..
                " (use ser.view for pointers)", 0)
        end
    end

    local enc

    local function enc_table(t, d)
        if d > max_depth then
            error("luaser: nesting depth exceeded " .. max_depth .. " (circular reference?)", 0)
        end
        local n = #t
        local h = 0
        if n == 0 then
            for _ in next, t do h = h + 1 end
        else
            for k in next, t do
                if type(k) ~= "number" or k < 1 or k > n or k ~= floor(k) then h = h + 1 end
            end
        end
        d = d + 1
        if pos + 12 > cap then grow(pos + 12) end

        if h == 0 then
            buf[pos] = 0x0B
            pos = pos + 1
            put_varint(n)
            for i = 1, n do
                local x = t[i]
                local tx = type(x)
                if tx == "number" then
                    enc_num(x)
                elseif tx == "string" then
                    enc_str(x)
                else
                    enc(x, d)
                end
            end
        elseif n == 0 then
            buf[pos] = 0x0C
            pos = pos + 1
            put_varint(h)
            for k, v in next, t do
                if type(k) == "string" then enc_str(k) else enc(k, d) end
                local tv = type(v)
                if tv == "number" then
                    enc_num(v)
                elseif tv == "string" then
                    enc_str(v)
                else
                    enc(v, d)
                end
            end
        else
            buf[pos] = 0x0D
            pos = pos + 1
            put_varint(n)
            put_varint(h)
            for i = 1, n do
                local x = t[i]
                local tx = type(x)
                if tx == "number" then
                    enc_num(x)
                elseif tx == "string" then
                    enc_str(x)
                else
                    enc(x, d)
                end
            end
            for k, v in next, t do
                if type(k) ~= "number" or k < 1 or k > n or k ~= floor(k) then
                    if type(k) == "string" then enc_str(k) else enc(k, d) end
                    local tv = type(v)
                    if tv == "number" then
                        enc_num(v)
                    elseif tv == "string" then
                        enc_str(v)
                    else
                        enc(v, d)
                    end
                end
            end
        end
    end

    enc = function(v, d)
        local tv = type(v)
        if tv == "number" then
            return enc_num(v)
        elseif tv == "string" then
            return enc_str(v)
        elseif tv == "table" then
            return enc_table(v, d)
        elseif tv == "boolean" then
            if pos + 1 > cap then grow(pos + 1) end
            buf[pos] = v and 0x03 or 0x02
            pos = pos + 1
        elseif tv == "nil" then
            if pos + 1 > cap then grow(pos + 1) end
            buf[pos] = 0x01
            pos = pos + 1
        elseif tv == "cdata" then
            return enc_cdata(v)
        else
            error("luaser: type '" .. tv .. "' is not supported", 0)
        end
    end

    local function encode_raw(v)
        buf[0] = 0xB1
        buf[1] = 0x10 + (use_dict and 1 or 0)
        pos = 2
        if use_dict then seen, nseen = {}, 0 end
        enc(v, 0)
        seen = nil
        return buf, pos
    end

    local function encode(v)
        local b, n = encode_raw(v)
        return ffi_string(b, n)
    end

    local p, rp, len = ffi_cast(CU8P, 0), 0, 0
    local dict, ndict, dict_on = nil, 0, false

    local function get_varint()
        local r, mul = 0, 1
        for _ = 1, 5 do
            if rp >= len then error(EOF_MSG, 0) end
            local b = p[rp]
            rp = rp + 1
            if b < 128 then return r + b * mul end
            r = r + (b - 128) * mul
            mul = mul * 128
        end
        error("luaser: corrupted varint", 0)
    end

    local function dec_i64()
        if rp + 8 > len then error(EOF_MSG, 0) end
        local x = ffi_cast(I64P, p + rp)[0]
        rp = rp + 8
        if x >= -MAXSAFE_I and x <= MAXSAFE_I then return tonumber(x) end
        return x
    end

    local function dec_u64()
        if rp + 8 > len then error(EOF_MSG, 0) end
        local x = ffi_cast(U64P, p + rp)[0]
        rp = rp + 8
        if x <= MAXSAFE_U then return tonumber(x) end
        return x
    end

    local function dec_typed()
        if rp >= len then error(EOF_MSG, 0) end
        local kind = p[rp]
        rp = rp + 1
        local sz = KSIZE[kind]
        if not sz then error("luaser: unknown array type " .. kind, 0) end
        local n = get_varint()
        local bytes = n * sz
        if bytes > len - rp then error(EOF_MSG, 0) end
        local src = p + rp
        rp = rp + bytes
        if cdata_arrays then
            local out = ffi_new(VLA_CT[kind], n)
            ffi_copy(out, src, bytes)
            return out
        end
        if kind == 0 then return ffi_string(src, n) end
        local t = table_new(n, 0)
        local cp = ffi_cast(PTR_CT[kind], src)
        if kind < 8 then
            for i = 1, n do t[i] = cp[i - 1] end
        elseif kind == 8 then
            for i = 1, n do
                local x = cp[i - 1]
                if x >= -MAXSAFE_I and x <= MAXSAFE_I then t[i] = tonumber(x) else t[i] = x end
            end
        else
            for i = 1, n do
                local x = cp[i - 1]
                if x <= MAXSAFE_U then t[i] = tonumber(x) else t[i] = x end
            end
        end
        return t
    end

    local dec

    local function dec_array(d)
        local n = get_varint()
        if n > len - rp then error("luaser: corrupted array length", 0) end
        if d > max_depth then error("luaser: nesting depth exceeded", 0) end
        d = d + 1
        local t = table_new(n, 0)
        for i = 1, n do t[i] = dec(d) end
        return t
    end

    local function dec_map(d)
        local h = get_varint()
        if h * 2 > len - rp then error("luaser: corrupted map length", 0) end
        if d > max_depth then error("luaser: nesting depth exceeded", 0) end
        d = d + 1
        local t = table_new(0, h)
        for _ = 1, h do
            local k = dec(d)
            local v = dec(d)
            if k ~= nil and k == k then t[k] = v end
        end
        return t
    end

    local function dec_mixed(d)
        local n = get_varint()
        local h = get_varint()
        if n + h * 2 > len - rp then error("luaser: corrupted table lengths", 0) end
        if d > max_depth then error("luaser: nesting depth exceeded", 0) end
        d = d + 1
        local t = table_new(n, h)
        for i = 1, n do t[i] = dec(d) end
        for _ = 1, h do
            local k = dec(d)
            local v = dec(d)
            if k ~= nil and k == k then t[k] = v end
        end
        return t
    end

    dec = function(d)
        if rp >= len then error(EOF_MSG, 0) end
        local t = p[rp]
        rp = rp + 1
        if t >= 128 then return t - 192 end
        if t >= 32 and t < 64 then
            local n = t - 32
            if rp + n > len then error(EOF_MSG, 0) end
            local s = ffi_string(p + rp, n)
            rp = rp + n
            if dict_on and n >= 3 then
                ndict = ndict + 1; dict[ndict] = s
            end
            return s
        end
        if t == 0x0F then
            local id = get_varint()
            local s = dict and dict[id + 1]
            if s == nil then error("luaser: invalid string reference", 0) end
            return s
        elseif t == 0x0B then
            return dec_array(d)
        elseif t == 0x0C then
            return dec_map(d)
        elseif t == 0x0D then
            return dec_mixed(d)
        elseif t == 0x07 then
            if rp + 8 > len then error(EOF_MSG, 0) end
            local v = ffi_cast(F64P, p + rp)[0]
            rp = rp + 8
            return v
        elseif t == 0x06 then
            if rp + 4 > len then error(EOF_MSG, 0) end
            local v = ffi_cast(I32P, p + rp)[0]
            rp = rp + 4
            return v
        elseif t == 0x05 then
            if rp + 2 > len then error(EOF_MSG, 0) end
            local v = ffi_cast(I16P, p + rp)[0]
            rp = rp + 2
            return v
        elseif t == 0x04 then
            if rp >= len then error(EOF_MSG, 0) end
            local v = p[rp]
            rp = rp + 1
            if v >= 128 then return v - 256 end
            return v
        elseif t == 0x0A then
            local n = get_varint()
            if n > len - rp then error(EOF_MSG, 0) end
            local s = ffi_string(p + rp, n)
            rp = rp + n
            if dict_on and n >= 3 and n <= 64 then
                ndict = ndict + 1; dict[ndict] = s
            end
            return s
        elseif t == 0x03 then
            return true
        elseif t == 0x02 then
            return false
        elseif t == 0x01 then
            return nil
        elseif t == 0x08 then
            return dec_i64()
        elseif t == 0x09 then
            return dec_u64()
        elseif t == 0x0E then
            return dec_typed()
        end
        error(("luaser: unknown tag 0x%02X (offset %d)"):format(t, rp - 1), 0)
    end

    local function decode(s, n)
        if type(s) == "string" then
            p, len = ffi_cast(CU8P, s), #s
        else
            p, len = ffi_cast(CU8P, s), n
            if not len then error("luaser.decode: length required for pointer", 2) end
        end
        if len < 3 or p[0] ~= 0xB1 then error("luaser: invalid data signature", 0) end
        local ver = rshift(p[1], 4)
        if ver ~= 1 then error("luaser: unsupported format version " .. ver, 0) end
        dict_on = band(p[1], 1) == 1
        dict, ndict = dict_on and {} or nil, 0
        rp = 2
        local v = dec(0)
        local used = rp
        dict = nil
        if used ~= len then error("luaser: trailing extra data (" .. (len - used) .. " bytes)", 0) end
        return v
    end

    local function shrink(size)
        cap = size or 65536
        buf = ffi_new("uint8_t[?]", cap)
    end

    return {
        encode = encode, encode_raw = encode_raw, decode = decode, shrink = shrink,
    }
end

local M = { VERSION = 1, new = new }

function M.view(kind, ptr, count)
    local k = KIND_ID[kind]
    if not k then error("luaser.view: unknown type '" .. tostring(kind) .. "'", 2) end
    return ffi_new(CT_VIEW, ptr, count, k)
end

local default = new()
M.encode      = default.encode
M.encode_raw  = default.encode_raw
M.decode      = default.decode
M.shrink      = default.shrink

return M