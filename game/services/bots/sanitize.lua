-- game/services/bots/sanitize.lua
local utf8_sequence_len = function (text, i, n)
    local b0 = text:byte(i)

    if b0 < 128 then
        return 1
    end

    if b0 >= 194 and b0 <= 223 then
        local b1 = i < n and text:byte(i + 1)

        if b1 and b1 >= 128 and b1 <= 191 then
            return 2
        end

        return nil
    end

    if b0 >= 224 and b0 <= 239 then
        local b1 = i + 1 <= n and text:byte(i + 1)

        if not b1 then
            return nil
        end

        local lo, hi = 128, 191

        if b0 == 224 then
            lo = 160
        end

        if b0 == 237 then
            hi = 159
        end

        if b1 < lo or b1 > hi then
            return nil
        end

        local b2 = i + 2 <= n and text:byte(i + 2)

        if b2 and b2 >= 128 and b2 <= 191 then
            return 3
        end

        return nil
    end

    if b0 >= 240 and b0 <= 244 then
        local b1 = i + 1 <= n and text:byte(i + 1)

        if not b1 then
            return nil
        end

        local lo, hi = 128, 191

        if b0 == 240 then
            lo = 144
        end

        if b0 == 244 then
            hi = 143
        end

        if b1 < lo or b1 > hi then
            return nil
        end

        local b2 = i + 2 <= n and text:byte(i + 2)
        local b3 = i + 3 <= n and text:byte(i + 3)

        if b2 and b3 and b2 >= 128 and b2 <= 191 and b3 >= 128 and b3 <= 191 then
            return 4
        end

        return nil
    end

    return nil
end

local sanitize = function (text)
    if type(text) ~= "string" then
        return ""
    end

    local n = #text

    for i = 1, n do
        if text:byte(i) >= 128 then
            local out = {}
            local pos = 1

            while pos <= n do
                local len = utf8_sequence_len(text, pos, n)

                if len then
                    out[#out + 1] = text:sub(pos, pos + len - 1)
                    pos = pos + len
                else
                    out[#out + 1] = "?"
                    pos = pos + 1
                end
            end

            return table.concat(out)
        end
    end

    return text
end

local exports = {}

exports.sanitize = sanitize

return exports