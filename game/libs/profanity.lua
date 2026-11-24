-- game/libs/profanity.lua
local logs = require("luhtp.logs")
local words_source = require("libs.profanity_words")

local string_byte = string.byte
local string_char = string.char
local string_sub = string.sub
local string_rep = string.rep
local string_find = string.find
local string_format = string.format
local table_concat = table.concat
local table_unpack = table.unpack or unpack

local fold = {}

for b = 65, 90 do
    fold[b] = b + 32
end

local ru_lower = "абвгдеёжзийклмнопрстуфхцчшщъыьэюя"
local ru_upper = "АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ"
local ru_targets = "adbfgeeBCijk" .. "lmhospcty" .. "DxnuvwzEFrqG"

for i = 0, 32 do
    local target = string_byte(ru_targets, i + 1)
    local lo1, lo2 = string_byte(ru_lower, i * 2 + 1, i * 2 + 2)
    local up1, up2 = string_byte(ru_upper, i * 2 + 1, i * 2 + 2)
    fold[lo1 * 256 + lo2] = target
    fold[up1 * 256 + up2] = target
end

local star_cache = {}

for i = 1, 64 do
    star_cache[i] = string_rep("*", i)
end

local norm_buf = {}
local pos_map = {}
local char_cnt = {}

local normalize = function (text)
    local bytes = #text
    local m = 0
    local n = 0
    local i = 1

    while i <= bytes do
        local b = string_byte(text, i)

        if b < 0x80 then
            local c = fold[b] or b
            i = i + 1

            if m > 0 and norm_buf[m] == c then
                char_cnt[n] = char_cnt[n] + 1
            else
                m = m + 1
                n = n + 1
                norm_buf[m] = c
                pos_map[n] = i - 1
                char_cnt[n] = 1
            end
        elseif b == 0xD0 or b == 0xD1 then
            local b2 = string_byte(text, i + 1)

            if not b2 then
                i = i + 1
            else
                local c = fold[b * 256 + b2] or 1
                i = i + 2

                if m > 0 and norm_buf[m] == c then
                    char_cnt[n] = char_cnt[n] + 1
                else
                    m = m + 1
                    n = n + 1
                    norm_buf[m] = c
                    pos_map[n] = i - 2
                    char_cnt[n] = 1
                end
            end
        else
            local step = 1

            if b >= 0xF0 then
                step = 4
            elseif b >= 0xE0 then
                step = 3
            elseif b >= 0xC0 then
                step = 2
            end

            if i + step - 1 > bytes then
                step = 1
            end

            i = i + step

            if m > 0 and norm_buf[m] == 1 then
                char_cnt[n] = char_cnt[n] + 1
            else
                m = m + 1
                n = n + 1
                norm_buf[m] = 1
                pos_map[n] = i - step
                char_cnt[n] = 1
            end
        end
    end

    if m == 0 then
        return "", 0
    end

    pos_map[n + 1] = bytes + 1

    return string_char(table_unpack(norm_buf, 1, m)), n
end

local words = {}
local seen = {}
local word_count = 0

local add = function (raw)
    if type(raw) ~= "string" or #raw < 2 or #raw > 64 then
        logs:write("warning", string_format(
            "[libs/profanity.lua] Некорректное слово для фильтра. тип: %s, размер: %s",
                type(raw), tostring(type(raw) == "string" and #raw or nil)))
        return false
    end

    local norm, n = normalize(raw)

    if n == 0 or #norm < 2 or #norm > 48 then
        logs:write("warning", string_format(
            "[libs/profanity.lua] Слово фильтра не прошло нормализацию. размер: %d",
                #raw))
        return false
    end

    if seen[norm] then
        return false
    end

    seen[norm] = true
    word_count = word_count + 1
    words[word_count] = norm

    return true
end

for i = 1, #words_source do
    add(words_source[i])
end

logs:write("info", string_format(
    "[libs/profanity.lua] Загружено слов в фильтр: %d",
        word_count))

local matches = {}
local chunks = {}

local filter = function (text)
    if type(text) ~= "string" or #text == 0 then
        return text, 0
    end

    local norm, n = normalize(text)

    if n == 0 or word_count == 0 then
        return text, 0
    end

    local nm = 0

    for w = 1, word_count do
        local word = words[w]
        local s = string_find(norm, word, 1, true)

        while s do
            local e = s + #word - 1
            local os = s

            while s > 1 do
                local pb = string_byte(norm, s - 1)

                if (pb >= 65 and pb <= 90) or (pb >= 97 and pb <= 122) then
                    s = s - 1
                else
                    break
                end
            end

            while e < n do
                local nb = string_byte(norm, e + 1)

                if (nb >= 65 and nb <= 90) or (nb >= 97 and nb <= 122) then
                    e = e + 1
                else
                    break
                end
            end

            nm = nm + 1
            matches[nm * 2 - 1] = s
            matches[nm * 2] = e
            s = string_find(norm, word, os + 1, true)
        end
    end

    if nm == 0 then
        return text, 0
    end

    for a = 2, nm do
        local s = matches[a * 2 - 1]
        local e = matches[a * 2]
        local b = a - 1

        while b >= 1 and matches[b * 2 - 1] > s do
            matches[b * 2 + 1] = matches[b * 2 - 1]
            matches[b * 2 + 2] = matches[b * 2]
            b = b - 1
        end

        matches[b * 2 + 1] = s
        matches[b * 2 + 2] = e
    end

    local nc = 0
    local pos = 1
    local k = 1
    local hits = 0

    while k <= nm do
        local s = matches[k * 2 - 1]
        local e = matches[k * 2]
        k = k + 1

        while k <= nm and matches[k * 2 - 1] <= e do
            local e2 = matches[k * 2]

            if e2 > e then
                e = e2
            end

            k = k + 1
        end

        local b_start = pos_map[s]
        local b_end = pos_map[e + 1] - 1

        if b_start > pos then
            nc = nc + 1
            chunks[nc] = string_sub(text, pos, b_start - 1)
        end

        local stars = 0

        for c = s, e do
            stars = stars + char_cnt[c]
        end

        nc = nc + 1
        chunks[nc] = star_cache[stars] or string_rep("*", stars)
        pos = b_end + 1
        hits = hits + 1
    end

    if pos <= #text then
        nc = nc + 1
        chunks[nc] = string_sub(text, pos)
    end

    return table_concat(chunks, "", 1, nc), hits
end

local exports = {}

exports.filter = filter
exports.add = add

return exports