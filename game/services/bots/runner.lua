-- game/services/bots/runner.lua
local logs = require("luhtp.logs")
local luhtp = require("luhtp.init")
local cjson = require("cjson")
local llm = require("services.ai.llm")
local ai_config = require("services.ai.config")
local states_provider = require("states.ai.provider")
local states_prompt = require("states.bots.prompt")
local bots_store = require("services.bots.store")
local bots_config = require("services.bots.config")
local bots_modules = require("services.bots.modules.init")
local sanitize = require("services.bots.sanitize").sanitize
local bots_context = require("services.bots.context")
local bots_executor = require("services.bots.executor")
local user_get = require("services.user.get")
local spawn_spawn = require("services.grid.spawn.spawn")
local quests_info = require("services.quests.info")

local MAX_NOTE = 1200
local MAX_DID = 100
local MAX_REPORT = 4000
local MAX_RESUMES = 4

local resolve_provider = function (bot)
    local provider_name = type(bot.model_provider) == "string" and bot.model_provider or ""

    if provider_name == "" then
        for _, info in pairs(states_provider) do
            if info.model == bot.model_slug then
                provider_name = info.provider
                break
            end
        end
    end

    if provider_name == "" then
        local first = ai_config.first()

        if first then
            provider_name = first
        end
    end

    if provider_name == "" then
        return nil, "bots.provider_missing"
    end

    local provider = ai_config.get(provider_name)

    if not provider then
        return nil, "bots.provider_missing"
    end

    return provider
end

local trim = function (text, max_len)
    if type(text) ~= "string" then
        return ""
    end

    if #text <= max_len then
        return text
    end

    return text:sub(1, max_len) .. "...(обрезано)"
end

local normalize_json = function (text)
    if not text:find(',%s*"%s*[%]}]') then
        return text
    end

    local out = {}
    local in_string = false
    local escaped = false
    local n = #text
    local i = 1

    while i <= n do
        local ch = text:sub(i, i)

        if in_string then
            out[#out + 1] = ch

            if escaped then
                escaped = false
            elseif ch == "\\" then
                escaped = true
            elseif ch == '"' then
                in_string = false
            end

            i = i + 1
        elseif ch == '"' then
            in_string = true
            out[#out + 1] = ch
            i = i + 1
        elseif ch == "," then
            local j = i + 1

            while j <= n do
                local nxt = text:sub(j, j)

                if nxt == " " or nxt == "\n" or nxt == "\t" or nxt == "\r" then
                    j = j + 1
                else
                    break
                end
            end

            if text:sub(j, j) == '"' then
                local k = j + 1

                while k <= n do
                    local nxt = text:sub(k, k)

                    if nxt == " " or nxt == "\n" or nxt == "\t" or nxt == "\r" then
                        k = k + 1
                    else
                        break
                    end
                end

                local closing = text:sub(k, k)

                if closing == "}" or closing == "]" then
                    i = k
                else
                    out[#out + 1] = ch
                    i = i + 1
                end
            else
                out[#out + 1] = ch
                i = i + 1
            end
        else
            out[#out + 1] = ch
            i = i + 1
        end
    end

    return table.concat(out)
end

local repair_json = function (text)
    local stack = {}
    local out = {}
    local in_string = false
    local escaped = false
    local n = #text

    for i = 1, n do
        local ch = text:sub(i, i)

        if in_string then
            out[#out + 1] = ch

            if escaped then
                escaped = false
            elseif ch == "\\" then
                escaped = true
            elseif ch == '"' then
                in_string = false
            end
        elseif ch == '"' then
            in_string = true
            out[#out + 1] = ch
        elseif ch == "{" or ch == "[" then
            stack[#stack + 1] = ch
            out[#out + 1] = ch
        elseif ch == "}" or ch == "]" then
            local open = stack[#stack]

            if (ch == "}" and open == "{") or (ch == "]" and open == "[") then
                stack[#stack] = nil
            end

            out[#out + 1] = ch
        elseif ch == "," then
            local j = i + 1

            while j <= n do
                local nxt = text:sub(j, j)

                if nxt == " " or nxt == "\n" or nxt == "\t" or nxt == "\r" then
                    j = j + 1
                else
                    break
                end
            end

            local nxt = text:sub(j, j)

            if nxt ~= "}" and nxt ~= "]" then
                out[#out + 1] = ch
            end
        else
            out[#out + 1] = ch
        end
    end

    if in_string or escaped then
        out[#out + 1] = '"'
    end

    for i = #stack, 1, -1 do
        out[#out + 1] = stack[i] == "{" and "}" or "]"
    end

    return table.concat(out)
end

local salvage_actions = function (text)
    local key_pos = text:find('"actions"', 1, true)

    if not key_pos then
        return nil
    end

    local arr_start = text:find("[", key_pos, true)

    if not arr_start then
        return nil
    end

    local actions = {}
    local i = arr_start + 1
    local n = #text

    while i <= n do
        local ch = text:sub(i, i)

        if ch == "]" then
            break
        end

        if ch == "{" then
            local depth = 0
            local in_string = false
            local escaped = false
            local j = i

            while j <= n do
                local c = text:sub(j, j)

                if in_string then
                    if escaped then
                        escaped = false
                    elseif c == "\\" then
                        escaped = true
                    elseif c == '"' then
                        in_string = false
                    end
                elseif c == '"' then
                    in_string = true
                elseif c == "{" then
                    depth = depth + 1
                elseif c == "}" then
                    depth = depth - 1

                    if depth == 0 then
                        break
                    end
                end

                j = j + 1
            end

            local ok, obj = pcall(cjson.decode, text:sub(i, j))

            if ok and type(obj) == "table" then
                actions[#actions + 1] = obj
            end

            i = j + 1
        else
            i = i + 1
        end
    end

    return actions
end

local salvage_note = function (text)
    local pos = nil
    local from = 1

    while true do
        local p = text:find('"note"', from, true)

        if not p then
            break
        end

        pos = p
        from = p + 6
    end

    if not pos then
        return nil
    end

    local i = pos + 6
    local n = #text

    while i <= n and text:sub(i, i) ~= ":" do
        i = i + 1
    end

    i = i + 1

    while i <= n do
        local ch = text:sub(i, i)

        if ch == " " or ch == "\t" or ch == "\n" or ch == "\r" then
            i = i + 1
        else
            break
        end
    end

    if text:sub(i, i) ~= '"' then
        return nil
    end

    i = i + 1
    local out = {}

    while i <= n do
        local ch = text:sub(i, i)

        if ch == "\\" then
            local nxt = text:sub(i + 1, i + 1)

            if nxt == '"' then
                out[#out + 1] = '"'
                i = i + 2
            elseif nxt == "\\" then
                out[#out + 1] = "\\"
                i = i + 2
            elseif nxt == "n" then
                out[#out + 1] = "\n"
                i = i + 2
            elseif nxt == "t" then
                out[#out + 1] = "\t"
                i = i + 2
            elseif nxt == "" then
                break
            else
                out[#out + 1] = ch
                i = i + 1
            end
        elseif ch == '"' then
            break
        else
            out[#out + 1] = ch
            i = i + 1
        end
    end

    return table.concat(out)
end

local extract_json = function (text)
    if type(text) ~= "string" then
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

    local normalized = normalize_json(candidate)

    if normalized ~= candidate then
        ok, data = pcall(cjson.decode, normalized)

        if ok and type(data) == "table" then
            logs:write("warning", string.format(
                "[services/bots/runner.lua] Ответ модели содержал лишние кавычки в JSON, исправлено. размер: %d",
                    #candidate))

            return data
        end

        candidate = normalized
    end

    local last_pos = nil

    for i = #candidate, 1, -1 do
        if candidate:sub(i, i) == "}" then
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

    ok, data = pcall(cjson.decode, repair_json(candidate))

    if ok and type(data) == "table" then
        return data
    end

    ok, data = pcall(cjson.decode, repair_json(trimmed))

    if ok and type(data) == "table" then
        return data
    end

    local salvaged_actions = salvage_actions(candidate)

    if salvaged_actions and #salvaged_actions > 0 then
        logs:write("warning", string.format(
            "[services/bots/runner.lua] JSON ответа модели не разобрался, действия восстановлены частично. восстановлено: %d",
                #salvaged_actions))

        return {
            actions = salvaged_actions,
            note = salvage_note(candidate)
        }
    end

    return nil, "bot.json_invalid"
end

local call_llm = function (provider, slug, system, messages, thinking)
    local input_bytes = #system

    for i = 1, #messages do
        local content = messages[i].content

        if type(content) == "string" then
            input_bytes = input_bytes + #content
        end
    end

    local ok_start, req, start_err = pcall(llm.start, provider, slug, system, messages, thinking)

    if not ok_start then
        logs:write("error", string.format(
            "[services/bots/runner.lua] Краш запуска запроса к модели. модель: %s, ошибка: %s",
                tostring(slug), tostring(req)))
        return nil, input_bytes, "ai.request_failed"
    end

    if not req then
        return nil, input_bytes, start_err or "ai.request_failed"
    end

    local ok_exec, res, http_err = pcall(llm.execute, req)

    if not ok_exec then
        logs:write("error", string.format(
            "[services/bots/runner.lua] Краш выполнения запроса к модели. модель: %s, ошибка: %s",
                tostring(slug), tostring(res)))
        return nil, input_bytes, "ai.request_failed"
    end

    if not res then
        return nil, input_bytes, http_err or "ai.request_failed"
    end

    if type(res.status) ~= "number" or res.status >= 400 then
        logs:write("warning", string.format(
            "[services/bots/runner.lua] Модель вернула ошибку. модель: %s, статус: %s",
                tostring(slug), tostring(res.status)))
        return nil, input_bytes, "ai.provider_error"
    end

    local ok_parse, text, parse_err = pcall(llm.parse, provider.parser, res.status, res.body)

    if not ok_parse then
        logs:write("error", string.format(
            "[services/bots/runner.lua] Краш разбора ответа модели. модель: %s, ошибка: %s",
                tostring(slug), tostring(text)))
        return nil, input_bytes, "ai.parse_failed"
    end

    if not text then
        return nil, input_bytes, parse_err or "ai.parse_failed"
    end

    if type(text) ~= "string" or text == "" then
        return nil, input_bytes, "ai.empty_response"
    end

    return text, input_bytes, nil
end

local quest_done_ids = function (user_id)
    local quests, err = quests_info(user_id)

    if not quests then
        return err
    end

    local ids = {}

    local collect = function (rows)
        for i = 1, #rows do
            if rows[i].done == 1 then
                ids[#ids + 1] = rows[i].id
            end
        end
    end

    collect(quests.quests or {})
    collect(quests.daily or {})

    if #ids == 0 then
        return "none"
    end

    return table.concat(ids, ",")
end

local build_report = function (results, summary)
    local lines = {}

    if type(results) == "table" and #results > 0 then
        for i = 1, #results do
            lines[#lines + 1] = results[i]
        end
    end

    local text = summary

    if #lines > 0 then
        text = text .. "\n" .. table.concat(lines, "\n")
    end

    return trim(text, MAX_REPORT)
end

local execute_stage = function (bot, tick_at, stage, actions, modules_state, input_bytes, raw, add_did)
    local label = "stage " .. tostring(stage)

    if type(actions) ~= "table" then
        logs:write("warning", string.format(
            "[services/bots/runner.lua] Действия бота не являются массивом. bot_id: %d, этап: %d, тип: %s",
                bot.id, stage, type(actions)))
        actions = {}
    end

    local ok, results, summary = pcall(
        bots_executor.execute, bot.user_id, actions, label, modules_state)

    if not ok then
        local err_text = trim(tostring(results), MAX_REPORT)

        logs:write("error", string.format(
            "[services/bots/runner.lua] Краш исполнителя действий бота. bot_id: %d, этап: %d, ошибка: %s",
                bot.id, stage, err_text))
        bots_store.log_add(bot.id, tick_at, stage, "error", err_text)

        return nil
    end

    if type(results) ~= "table" or type(summary) ~= "string" then
        logs:write("error", string.format(
            "[services/bots/runner.lua] Исполнитель вернул некорректные данные. bot_id: %d, этап: %d",
                bot.id, stage))
        bots_store.log_add(bot.id, tick_at, stage, "error", "executor returned invalid data")

        return nil
    end

    local report = build_report(results, summary)

    add_did(results, "s" .. tostring(stage) .. ":")

    bots_store.log_add(bot.id, tick_at, stage, "actions", report)
    bots_store.log_add(bot.id, tick_at, stage, "info", string.format(
        "%s, промт: %d байт, ответ: %d байт", summary, input_bytes, #raw))

    return report
end

local get_status = function (bot)
    local status_now, status_err = bots_context.status(bot.user_id)

    if not status_now then
        logs:write("warning", string.format(
            "[services/bots/runner.lua] Не удалось получить статус бота. bot_id: %d, ошибка: %s",
                bot.id, tostring(status_err)))

        return {}
    end

    return status_now
end

local encode_status = function (bot)
    local ok, encoded = pcall(cjson.encode, get_status(bot))

    if not ok or type(encoded) ~= "string" then
        logs:write("error", string.format(
            "[services/bots/runner.lua] Не удалось закодировать статус бота. bot_id: %d, ошибка: %s",
                bot.id, tostring(encoded)))

        return "{}"
    end

    return encoded
end

local update_memory = function (memory, note)
    if type(note) == "string" and note ~= "" then
        if #note > MAX_NOTE then
            return note:sub(1, MAX_NOTE)
        end

        return note
    end

    return memory
end

local validate_output = function (bot, stage, parsed)
    if type(parsed) ~= "table" then
        return nil
    end

    if parsed.actions ~= nil and type(parsed.actions) ~= "table" then
        logs:write("warning", string.format(
            "[services/bots/runner.lua] Поле actions не является массивом. bot_id: %d, этап: %d, тип: %s",
                bot.id, stage, type(parsed.actions)))
        parsed.actions = {}
    end

    if parsed.note ~= nil and type(parsed.note) ~= "string" then
        logs:write("warning", string.format(
            "[services/bots/runner.lua] Поле note не является строкой. bot_id: %d, этап: %d, тип: %s",
                bot.id, stage, type(parsed.note)))
        parsed.note = nil
    end

    return parsed
end

local parse_output = function (bot, stage, raw)
    if type(raw) ~= "string" or raw == "" then
        return nil, "bot.response_not_text"
    end

    local parsed, parse_err = extract_json(raw)

    if not parsed then
        return nil, parse_err or "bot.json_invalid"
    end

    local validated = validate_output(bot, stage, parsed)

    if not validated then
        return nil, "bot.json_invalid"
    end

    return validated
end

local pack_pending = function (ctx, next_stage)
    local ok, encoded = pcall(cjson.encode, {
        tick_at = ctx.tick_at,
        next_stage = next_stage,
        resumes = (ctx.resumes or 0) + 1,
        messages = ctx.messages,
        memory = ctx.memory,
        did = ctx.did,
        stage1_raw = ctx.stage1_raw
    })

    if not ok or type(encoded) ~= "string" then
        logs:write("error", string.format(
            "[services/bots/runner.lua] Не удалось упаковать состояние тика бота. bot_id: %d, этап: %d, ошибка: %s",
                ctx.bot.id, next_stage, tostring(encoded)))
        return nil
    end

    return encoded
end

local unpack_pending = function (raw)
    if type(raw) ~= "string" or raw == "" then
        return nil
    end

    local ok, data = pcall(cjson.decode, raw)

    if not ok or type(data) ~= "table" then
        return nil
    end

    if type(data.tick_at) ~= "number" or data.tick_at % 1 ~= 0 then
        return nil
    end

    if data.next_stage ~= 2 and data.next_stage ~= 3 then
        return nil
    end

    if type(data.messages) ~= "table" or #data.messages == 0 then
        return nil
    end

    for i = 1, #data.messages do
        local message = data.messages[i]

        if type(message) ~= "table" or type(message.role) ~= "string"
            or type(message.content) ~= "string" then
            return nil
        end
    end

    if type(data.did) ~= "table" then
        return nil
    end

    if data.memory ~= nil and type(data.memory) ~= "string" then
        return nil
    end

    if data.stage1_raw ~= nil and type(data.stage1_raw) ~= "string" then
        return nil
    end

    if data.resumes ~= nil and (type(data.resumes) ~= "number" or data.resumes % 1 ~= 0) then
        return nil
    end

    return data
end

local save_stage = function (ctx, next_stage)
    local packed = pack_pending(ctx, next_stage)

    if not packed then
        return nil, "bots.pending_invalid"
    end

    local saved, save_err = bots_store.save_pending(ctx.bot.id, ctx.tick_at, next_stage, packed)

    if not saved then
        logs:write("error", string.format(
            "[services/bots/runner.lua] Не удалось сохранить этап бота. bot_id: %d, этап: %d, ошибка: %s",
                ctx.bot.id, next_stage, tostring(save_err)))
        return nil, save_err
    end

    ctx.next_stage = next_stage

    return true
end

local ensure_spawned = function (bot)
    local user, err = user_get(bot.user_id)

    if not user then
        return nil, err or "common.player_not_found"
    end

    if type(user.count_cells) == "number" and user.count_cells > 0 then
        return user
    end

    local ok, released, spawn_err = spawn_spawn(bot.user_id, "en")

    if not ok then
        logs:write("error", string.format(
            "[services/bots/runner.lua] Спавн бота не выполнен. user_id: %d, ошибка: %s",
                bot.user_id, tostring(released)))
        return nil, released or spawn_err or "bots.spawn_failed"
    end

    logs:write("info", string.format(
        "[services/bots/runner.lua] Бот заспавнен. user_id: %d, освобождено клеток: %d",
            bot.user_id, #released))

    return user_get(bot.user_id)
end

local build_turn = function (bot, ctx)
    local memory = ctx.memory

    if type(memory) ~= "string" or memory == "" then
        memory = type(ctx.stage1_raw) == "string" and "no note written" or "no note"
    end

    local turn = {
        t = ctx.tick_at,
        did = ctx.did,
        status = get_status(bot),
        note = trim(sanitize(memory), MAX_NOTE)
    }

    local ok, encoded = pcall(cjson.encode, turn)

    if not ok or type(encoded) ~= "string" then
        logs:write("error", string.format(
            "[services/bots/runner.lua] Не удалось закодировать итог тика бота. bot_id: %d, ошибка: %s",
                bot.id, tostring(encoded)))
        return cjson.encode({ t = ctx.tick_at, note = "turn encode failed" })
    end

    return encoded
end

local load_pending = function (bot)
    local pending = bots_store.get_pending(bot.id)

    if not pending then
        return nil
    end

    local next_stage = pending.next_stage

    if type(next_stage) ~= "number" or next_stage % 1 ~= 0
        or (next_stage ~= 2 and next_stage ~= 3) then
        logs:write("warning", string.format(
            "[services/bots/runner.lua] Некорректный номер сохранённого этапа бота, запись удалена. bot_id: %d, этап: %s",
                bot.id, tostring(next_stage)))
        bots_store.clear_pending(bot.id)
        return nil
    end

    local snapshot = unpack_pending(pending.data)

    if not snapshot then
        logs:write("warning", string.format(
            "[services/bots/runner.lua] Сохранённый этап бота повреждён и удалён. bot_id: %d, этап: %d",
                bot.id, next_stage))
        bots_store.clear_pending(bot.id)
        return nil
    end

    local age = os.time() - snapshot.tick_at
    local max_age = bots_config.interval_seconds() * 4

    if age < 0 or age > max_age then
        logs:write("warning", string.format(
            "[services/bots/runner.lua] Сохранённый этап бота устарел и удалён. bot_id: %d, этап: %d, возраст: %d с",
                bot.id, next_stage, age))
        bots_store.clear_pending(bot.id)
        return nil
    end

    local resumes = snapshot.resumes or 0

    if resumes > MAX_RESUMES then
        logs:write("warning", string.format(
            "[services/bots/runner.lua] Сохранённый этап бота превысил лимит продолжений и удалён. bot_id: %d, этап: %d, продолжений: %d",
                bot.id, next_stage, resumes))
        bots_store.clear_pending(bot.id)
        return nil
    end

    snapshot.next_stage = next_stage
    snapshot.resumes = resumes

    return snapshot
end

local run_stages = function (bot, ctx, provider, system, thinking, modules_state, deadline)
    local add_did = function (lines, label)
        if type(lines) ~= "table" then
            return
        end

        for i = 1, #lines do
            if #ctx.did < MAX_DID then
                ctx.did[#ctx.did + 1] = label .. " " .. lines[i]
            end
        end
    end

    local tick_at = ctx.tick_at
    local start_stage = ctx.next_stage

    if start_stage <= 1 then
        local raw, input_bytes, llm_err = call_llm(provider, bot.model_slug, system, ctx.messages, thinking)

        if not raw then
            return nil, "llm_error", llm_err
        end

        ctx.stage1_raw = raw
        ctx.messages[#ctx.messages + 1] = { role = "assistant", content = raw }

        bots_store.log_add(bot.id, tick_at, 1, "ai", trim(raw, 4000))

        local parsed, parse_err = parse_output(bot, 1, raw)

        if not parsed then
            return nil, "parse_error", parse_err
        end

        if ctx.read_ids then
            local ok_read, read_err = pcall(bots_context.mark_read_all, bot.user_id, ctx.read_ids)

            if not ok_read then
                logs:write("error", string.format(
                    "[services/bots/runner.lua] Не удалось отметить сообщения прочитанными. bot_id: %d, ошибка: %s",
                        bot.id, tostring(read_err)))
            end

            ctx.read_ids = nil
        end

        if ctx.newest_global_id then
            local ok_seen, seen_err = pcall(bots_store.set_chat_seen, bot.id, ctx.newest_global_id)

            if not ok_seen then
                logs:write("error", string.format(
                    "[services/bots/runner.lua] Не удалось сохранить позицию глобального чата. bot_id: %d, ошибка: %s",
                        bot.id, tostring(seen_err)))
            end

            ctx.newest_global_id = nil
        end

        ctx.memory = update_memory(ctx.memory, parsed.note)

        local report = execute_stage(bot, tick_at, 1, parsed.actions, modules_state, input_bytes, raw, add_did)

        if not report then
            report = "stage 1: executor failed, no results"
        end

        local ok_quests, quests_done = pcall(quest_done_ids, bot.user_id)

        if not ok_quests then
            logs:write("error", string.format(
                "[services/bots/runner.lua] Не удалось получить список выполненных квестов. bot_id: %d, ошибка: %s",
                    bot.id, tostring(quests_done)))
            quests_done = "unknown"
        end

        ctx.messages[#ctx.messages + 1] = {
            role = "user",
            content = table.concat({
                "EXECUTION REPORT (stage 1):",
                report,
                "",
                "STATUS NOW (JSON):",
                encode_status(bot),
                "",
                "QUESTS DONE (claim them with claim_quest):",
                tostring(quests_done),
                "",
                "STAGE 2 of 3: fix errors, claim finished quests, continue your plan. Output your JSON."
            }, "\n")
        }
    end

    if start_stage <= 1 and os.time() >= deadline then
        local saved, save_err = save_stage(ctx, 2)

        if not saved then
            return nil, "pending_save_failed", save_err
        end

        return "paused"
    end

    if start_stage <= 2 then
        local raw, input_bytes, llm_err = call_llm(provider, bot.model_slug, system, ctx.messages, thinking)

        if not raw then
            logs:write("warning", string.format(
                "[services/bots/runner.lua] Ошибка этапа 2 бота. bot_id: %d, ошибка: %s",
                    bot.id, tostring(llm_err)))
            return nil, "llm_error", "stage2: " .. tostring(llm_err)
        end

        ctx.messages[#ctx.messages + 1] = { role = "assistant", content = raw }

        bots_store.log_add(bot.id, tick_at, 2, "ai", trim(raw, 4000))

        local parsed, parse_err = parse_output(bot, 2, raw)

        if not parsed then
            bots_store.log_add(bot.id, tick_at, 2, "error", trim(tostring(parse_err), MAX_REPORT))
            return nil, "parse_error", "stage2: " .. tostring(parse_err)
        end

        ctx.memory = update_memory(ctx.memory, parsed.note)

        local report = execute_stage(bot, tick_at, 2, parsed.actions, modules_state, input_bytes, raw, add_did)

        if not report then
            report = "stage 2: executor failed, no results"
        end

        ctx.messages[#ctx.messages + 1] = {
            role = "user",
            content = table.concat({
                "EXECUTION REPORT (stage 2):",
                report,
                "",
                "FINAL STATUS (JSON):",
                encode_status(bot),
                "",
                "STAGE 3 of 3: issue last actions if needed (may be none). You MUST write \"note\" - short memory for your next tick (goals, threats, friends, unfinished plans, max ~700 chars)."
            }, "\n")
        }
    end

    if start_stage <= 2 and os.time() >= deadline then
        local saved, save_err = save_stage(ctx, 3)

        if not saved then
            return nil, "pending_save_failed", save_err
        end

        return "paused"
    end

    do
        local raw, input_bytes, llm_err = call_llm(provider, bot.model_slug, system, ctx.messages, thinking)

        if not raw then
            logs:write("warning", string.format(
                "[services/bots/runner.lua] Ошибка этапа 3 бота. bot_id: %d, ошибка: %s",
                    bot.id, tostring(llm_err)))
            return nil, "llm_error", "stage3: " .. tostring(llm_err)
        end

        bots_store.log_add(bot.id, tick_at, 3, "ai", trim(raw, 4000))

        local parsed, parse_err = parse_output(bot, 3, raw)

        if not parsed then
            bots_store.log_add(bot.id, tick_at, 3, "error", trim(tostring(parse_err), MAX_REPORT))
        else
            ctx.memory = update_memory(ctx.memory, parsed.note)

            execute_stage(bot, tick_at, 3, parsed.actions, modules_state, input_bytes, raw, add_did)
        end
    end

    return "done"
end

local resume_run

local run_bot = function (bot)
    if not bots_store.set_busy(bot.id) then
        logs:write("warning", string.format(
            "[services/bots/runner.lua] Бот уже выполняет тик. bot_id: %d", bot.id))
        return false, "bots.busy"
    end

    local started_at = os.time()
    local error_text = nil
    local status_text = "ok"

    local finish = function (last_turn, status, error)
        local ok, err = pcall(bots_store.set_run_result, bot.id, last_turn, status, error)

        bots_store.clear_busy(bot.id)

        if not ok then
            logs:write("error", string.format(
                "[services/bots/runner.lua] Ошибка сохранения результата тика бота. bot_id: %d, ошибка: %s",
                    bot.id, tostring(err)))
            return nil, err
        end

        return true
    end

    local fail = function (status, err)
        status_text = status
        error(err)
    end

    local ok_check, check_err = pcall(function ()
        local user, user_err = ensure_spawned(bot)

        if not user then
            fail("user_missing", user_err or "common.player_not_found")
        end

        local provider, provider_err = resolve_provider(bot)

        if not provider then
            fail("provider_missing", provider_err)
        end

        local modules_state = bots_modules.decode(bot.modules)
        local modules_prompt = bots_modules.prompt(modules_state)
        local system = modules_prompt ~= "" and (states_prompt.system .. " " .. modules_prompt) or states_prompt.system
        local thinking = type(bot.thinking) == "string" and bot.thinking or nil

        local snapshot = load_pending(bot)
        local ctx

        if snapshot then
            ctx = {
                bot = bot,
                tick_at = snapshot.tick_at,
                messages = snapshot.messages,
                memory = snapshot.memory,
                did = snapshot.did,
                stage1_raw = snapshot.stage1_raw,
                resumes = snapshot.resumes,
                next_stage = snapshot.next_stage
            }

            logs:write("info", string.format(
                "[services/bots/runner.lua] Тик бота продолжен с сохранённого этапа. bot_id: %d, этап: %d",
                    bot.id, ctx.next_stage))
        else
            local last_turn = type(bot.last_turn) == "string" and bot.last_turn or "This is your first tick."
            local notes = type(bot.notes) == "string" and bot.notes ~= "" and sanitize(bot.notes) or "none"

            local context, newest_global_id, read_ids = bots_context.build(
                bot.user_id, bot.chat_seen_id or 0, true, modules_state)

            if not context then
                fail("context_failed", newest_global_id or "bots.context_failed")
            end

            local context_json, encode_err = bots_context.encode(context)

            if not context_json then
                fail("context_failed", encode_err)
            end

            ctx = {
                bot = bot,
                tick_at = started_at,
                messages = {},
                memory = nil,
                did = {},
                stage1_raw = nil,
                next_stage = 1,
                newest_global_id = newest_global_id,
                read_ids = read_ids
            }

            ctx.messages[1] = {
                role = "user",
                content = table.concat({
                    "PREVIOUS TURN (your memory):",
                    last_turn,
                    "",
                    "CURRENT SITUATION (JSON):",
                    context_json,
                    "",
                    "ADMIN NOTES (operator hints, high priority):",
                    notes,
                    "",
                    "STAGE 1 of 3: analyze the situation and output your JSON now."
                }, "\n")
            }
        end

        local deadline = started_at + bots_config.budget_seconds()
        local result, result_status, result_err = run_stages(
            bot, ctx, provider, system, thinking, modules_state, deadline)

        if result == "paused" then
            bots_store.clear_busy(bot.id)

            local ok_status, status_err = pcall(
                bots_store.set_status, bot.id, "paused", nil)

            if not ok_status then
                logs:write("error", string.format(
                    "[services/bots/runner.lua] Не удалось сохранить паузу тика бота. bot_id: %d, ошибка: %s",
                        bot.id, tostring(status_err)))
            end

            logs:write("warning", string.format(
                "[services/bots/runner.lua] Тик бота не завершён вовремя, этап сохранён. bot_id: %d, следующий этап: %d",
                    bot.id, ctx.next_stage))

            resume_run(bot)

            return
        end

        if not result then
            fail(result_status or "failed", result_err)
        end

        local turn_json = build_turn(bot, ctx)

        local cleared, clear_err = bots_store.clear_pending(bot.id)

        if not cleared then
            logs:write("error", string.format(
                "[services/bots/runner.lua] Не удалось очистить этап бота после тика. bot_id: %d, ошибка: %s",
                    bot.id, tostring(clear_err)))
        end

        local saved, save_err = finish(turn_json, "ok", nil)

        if not saved then
            logs:write("error", string.format(
                "[services/bots/runner.lua] Не удалось сохранить результат тика. bot_id: %d, ошибка: %s",
                    bot.id, tostring(save_err)))
        end
    end)

    if not ok_check then
        error_text = tostring(check_err)
        logs:write("error", string.format(
            "[services/bots/runner.lua] Тик бота завершился ошибкой. bot_id: %d, ошибка: %s",
                bot.id, error_text))
        bots_store.log_add(bot.id, started_at, 0, "error", trim(error_text, 2000))
        bots_store.clear_pending(bot.id)
        finish(bot.last_turn, status_text, error_text)
        return false, error_text
    end

    return true
end

local spawn_run = function (bot)
    luhtp.spawn(function ()
        local ok, err = pcall(run_bot, bot)

        if not ok then
            logs:write("error", string.format(
                "[services/bots/runner.lua] Критическая ошибка тика бота. bot_id: %d, ошибка: %s",
                    bot.id, tostring(err)))
            bots_store.clear_busy(bot.id)
        end
    end)
end

resume_run = function (bot)
    local delay_ms = bots_config.resume_delay_seconds() * 1000

    luhtp.spawn(function ()
        luhtp.sleep(delay_ms)

        local pending = bots_store.get_pending(bot.id)

        if not pending then
            return
        end

        if bots_store.is_busy(bot.id) then
            logs:write("warning", string.format(
                "[services/bots/runner.lua] Бот занят, продолжение этапа отложено. bot_id: %d",
                    bot.id))
            return
        end

        local fresh, fresh_err = bots_store.get(bot.id)

        if not fresh then
            logs:write("warning", string.format(
                "[services/bots/runner.lua] Бот не найден для продолжения этапа. bot_id: %d, ошибка: %s",
                    bot.id, tostring(fresh_err)))
            return
        end

        if fresh.enabled ~= 1 then
            logs:write("info", string.format(
                "[services/bots/runner.lua] Бот выключен, продолжение этапа пропущено. bot_id: %d",
                    bot.id))
            bots_store.clear_pending(bot.id)
            return
        end

        local ok, err = pcall(run_bot, fresh)

        if not ok then
            logs:write("error", string.format(
                "[services/bots/runner.lua] Критическая ошибка продолжения тика бота. bot_id: %d, ошибка: %s",
                    bot.id, tostring(err)))
            bots_store.clear_busy(bot.id)
        end
    end)
end

local exports = {}

exports.run_bot = run_bot
exports.spawn_run = spawn_run
exports.resume_run = resume_run
exports.extract_json = extract_json

return exports