-- game/services/bots/runner/extract_json.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")

local extract_json = function (text)
    if type(text) ~= "string" then
        logs:write("warning",
            string.format("[services/bots/runner/extract_json.lua] Ответ модели не является строкой. Тип: %s",
                type(text)))
        return nil, "bot.response_not_text"
    end

    local cleaned = text:gsub("```json", ""):gsub("```", "")
    local start_pos = cleaned:find("{", 1, true)

    if not start_pos then
        return nil, "bot.no_json"
    end

    local candidate = cleaned:sub(start_pos)
    local ok, data = pcall(cjson.decode, candidate)

    if ok and type(data) == "table" then
        return data
    end

    if candidate:find(',%s*"%s*[%]}]') then
        local out = {}
        local out_len = 0
        local chunk_start = 1
        local in_string = false
        local escaped = false
        local n = #candidate
        local i = 1

        while i <= n do
            local b = string.byte(candidate, i)

            if in_string then
                if escaped then
                    escaped = false
                elseif b == 92 then
                    escaped = true
                elseif b == 34 then
                    in_string = false
                end

                i = i + 1
            elseif b == 34 then
                in_string = true
                i = i + 1
            elseif b == 44 then
                local j = i + 1

                while j <= n do
                    local nb = string.byte(candidate, j)

                    if nb == 32 or nb == 10 or nb == 9 or nb == 13 then
                        j = j + 1
                    else
                        break
                    end
                end

                if string.byte(candidate, j) == 34 then
                    local k = j + 1

                    while k <= n do
                        local nb = string.byte(candidate, k)

                        if nb == 32 or nb == 10 or nb == 9 or nb == 13 then
                            k = k + 1
                        else
                            break
                        end
                    end

                    local closing = string.byte(candidate, k)

                    if closing == 125 or closing == 93 then
                        if i > chunk_start then
                            out_len = out_len + 1
                            out[out_len] = candidate:sub(chunk_start, i - 1)
                        end

                        chunk_start = k
                        i = k
                    else
                        i = i + 1
                    end
                else
                    i = i + 1
                end
            else
                i = i + 1
            end
        end

        if chunk_start <= n then
            out_len = out_len + 1
            out[out_len] = candidate:sub(chunk_start, n)
        end

        local normalized = table.concat(out, "", 1, out_len)

        if normalized ~= candidate then
            ok, data = pcall(cjson.decode, normalized)

            if ok and type(data) == "table" then
                logs:write("warning",
                    string.format("[services/bots/runner/extract_json.lua] Ответ модели содержал лишние кавычки в JSON, исправлено. размер: %d",
                        #candidate))
                return data
            end

            candidate = normalized
        end
    end

    local last_pos

    for i = #candidate, 1, -1 do
        if string.byte(candidate, i) == 125 then
            last_pos = i
            break
        end
    end

    if not last_pos then
        return nil, "bot.no_json"
    end

    local trimmed = candidate:sub(1, last_pos)

    ok, data = pcall(cjson.decode, trimmed)

    if ok and type(data) == "table" then
        return data
    end

    for attempt = 1, 2 do
        local source = attempt == 1 and candidate or trimmed
        local stack = {}
        local stack_len = 0
        local out = {}
        local out_len = 0
        local chunk_start = 1
        local in_string = false
        local escaped = false
        local n = #source

        for i = 1, n do
            local b = string.byte(source, i)

            if in_string then
                if escaped then
                    escaped = false
                elseif b == 92 then
                    escaped = true
                elseif b == 34 then
                    in_string = false
                end
            elseif b == 34 then
                in_string = true
            elseif b == 123 or b == 91 then
                stack_len = stack_len + 1
                stack[stack_len] = b
            elseif b == 125 or b == 93 then
                local open = stack[stack_len]

                if (b == 125 and open == 123) or (b == 93 and open == 91) then
                    stack[stack_len] = nil
                    stack_len = stack_len - 1
                end
            elseif b == 44 then
                local j = i + 1

                while j <= n do
                    local nb = string.byte(source, j)

                    if nb == 32 or nb == 10 or nb == 9 or nb == 13 then
                        j = j + 1
                    else
                        break
                    end
                end

                local nb = string.byte(source, j)

                if nb == 125 or nb == 93 then
                    if i > chunk_start then
                        out_len = out_len + 1
                        out[out_len] = source:sub(chunk_start, i - 1)
                    end

                    chunk_start = i + 1
                end
            end
        end

        if chunk_start <= n then
            out_len = out_len + 1
            out[out_len] = source:sub(chunk_start, n)
        end

        if in_string or escaped then
            out_len = out_len + 1
            out[out_len] = '"'
        end

        for i = stack_len, 1, -1 do
            out_len = out_len + 1
            out[out_len] = stack[i] == 123 and "}" or "]"
        end

        ok, data = pcall(cjson.decode, table.concat(out, "", 1, out_len))

        if ok and type(data) == "table" then
            return data
        end
    end

    local key_pos = candidate:find('"actions"', 1, true)

    if key_pos then
        local arr_start = candidate:find("[", key_pos, true)

        if arr_start then
            local salvaged_actions = {}
            local actions_len = 0
            local i = arr_start + 1
            local n = #candidate

            while i <= n do
                local b = string.byte(candidate, i)

                if b == 93 then
                    break
                end

                if b == 123 then
                    local depth = 0
                    local in_string = false
                    local escaped = false
                    local j = i

                    while j <= n do
                        local cb = string.byte(candidate, j)

                        if in_string then
                            if escaped then
                                escaped = false
                            elseif cb == 92 then
                                escaped = true
                            elseif cb == 34 then
                                in_string = false
                            end
                        elseif cb == 34 then
                            in_string = true
                        elseif cb == 123 then
                            depth = depth + 1
                        elseif cb == 125 then
                            depth = depth - 1

                            if depth == 0 then
                                break
                            end
                        end

                        j = j + 1
                    end

                    local obj_ok, obj = pcall(cjson.decode, candidate:sub(i, j))

                    if obj_ok and type(obj) == "table" then
                        actions_len = actions_len + 1
                        salvaged_actions[actions_len] = obj
                    end

                    i = j + 1
                else
                    i = i + 1
                end
            end

            if actions_len > 0 then
                local note
                local note_pos
                local from = 1

                while true do
                    local p = candidate:find('"note"', from, true)

                    if not p then
                        break
                    end

                    note_pos = p
                    from = p + 6
                end

                if note_pos then
                    local ni = note_pos + 6
                    local nn = #candidate

                    while ni <= nn and string.byte(candidate, ni) ~= 58 do
                        ni = ni + 1
                    end

                    ni = ni + 1

                    while ni <= nn do
                        local nb = string.byte(candidate, ni)

                        if nb == 32 or nb == 9 or nb == 10 or nb == 13 then
                            ni = ni + 1
                        else
                            break
                        end
                    end

                    if string.byte(candidate, ni) == 34 then
                        ni = ni + 1
                        local note_out = {}
                        local note_len = 0
                        local slice_start = ni

                        while ni <= nn do
                            local nb = string.byte(candidate, ni)

                            if nb == 92 then
                                local nxt = string.byte(candidate, ni + 1)

                                if nxt == 34 or nxt == 92 or nxt == 110 or nxt == 116 then
                                    if ni > slice_start then
                                        note_len = note_len + 1
                                        note_out[note_len] = candidate:sub(slice_start, ni - 1)
                                    end

                                    note_len = note_len + 1

                                    if nxt == 34 then
                                        note_out[note_len] = '"'
                                    elseif nxt == 92 then
                                        note_out[note_len] = "\\"
                                    elseif nxt == 110 then
                                        note_out[note_len] = "\n"
                                    else
                                        note_out[note_len] = "\t"
                                    end

                                    ni = ni + 2
                                    slice_start = ni
                                elseif nxt == nil then
                                    if ni > slice_start then
                                        note_len = note_len + 1
                                        note_out[note_len] = candidate:sub(slice_start, ni - 1)
                                    end

                                    slice_start = nn + 1
                                    break
                                else
                                    ni = ni + 1
                                end
                            elseif nb == 34 then
                                if ni > slice_start then
                                    note_len = note_len + 1
                                    note_out[note_len] = candidate:sub(slice_start, ni - 1)
                                end

                                slice_start = nn + 1
                                break
                            else
                                ni = ni + 1
                            end
                        end

                        if slice_start <= nn then
                            note_len = note_len + 1
                            note_out[note_len] = candidate:sub(slice_start, nn)
                        end

                        note = table.concat(note_out, "", 1, note_len)
                    end
                end

                logs:write("warning",
                    string.format("[services/bots/runner/extract_json.lua] JSON ответа модели не разобрался, действия восстановлены частично. восстановлено: %d",
                        actions_len))

                return {
                    actions = salvaged_actions,
                    note = note
                }
            end
        end
    end

    return nil, "bot.json_invalid"
end

return extract_json