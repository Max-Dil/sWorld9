-- main/libs/random_code.lua
local s_byte = string.byte
local s_char = string.char
local s_sub = string.sub
local math_random = math.random
local t_concat = table.concat

local DIGITS = "0123456789"
local TOKEN = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
local CHUNK = 32
local MAX_LENGTH = 64

local read_bytes = function (count)
    local file = io.open("/dev/urandom", "rb")

    if not file then
        return nil
    end

    local data = file:read(count)
    file:close()

    if type(data) ~= "string" or #data ~= count then
        return nil
    end

    return data
end

local random_bytes = function (count)
    local data = read_bytes(count)

    if data then
        return data
    end

    local chars = {}

    for i = 1, count do
        chars[i] = s_char(math_random(0, 255))
    end

    return t_concat(chars)
end

local valid_length = function (length)
    if type(length) ~= "number" or length % 1 ~= 0 or length < 1 or length > MAX_LENGTH then
        return false
    end

    return true
end

local digits = function (length)
    if not valid_length(length) then
        return nil
    end

    local chars = {}
    local index = 1

    while index <= length do
        local data = random_bytes(CHUNK)

        for i = 1, CHUNK do
            local value = s_byte(data, i)

            if value < 250 then
                local pos = value % 10 + 1
                chars[index] = s_sub(DIGITS, pos, pos)
                index = index + 1

                if index > length then
                    break
                end
            end
        end
    end

    return t_concat(chars)
end

local token = function (length)
    if not valid_length(length) then
        return nil
    end

    local chars = {}
    local index = 1
    local size = #TOKEN

    while index <= length do
        local data = random_bytes(CHUNK)

        for i = 1, CHUNK do
            local pos = s_byte(data, i) % size + 1
            chars[index] = s_sub(TOKEN, pos, pos)
            index = index + 1

            if index > length then
                break
            end
        end
    end

    return t_concat(chars)
end

local exports = {}

exports.digits = digits
exports.token = token

return exports