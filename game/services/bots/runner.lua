-- game/services/bots/runner.lua
local logs = require("luhtp.logs")
local luhtp = require("luhtp.init")
local cjson = require("cjson")
local llm = require("services.ai.llm")
local ai_config = require("services.ai.config")
local states_provider = require("states.ai.provider")
local states_prompt = require("states.bots.prompt")
local bots_store = require("services.bots.store")
local sanitize = require("services.bots.sanitize").sanitize
local bots_context = require("services.bots.context")
local bots_executor = require("services.bots.executor")
local user_get = require("services.user.get")
local spawn_spawn = require("services.grid.spawn.spawn")
local quests_info = require("services.quests.info")

local MAX_NOTE = 1200
local MAX_DID = 100
local MAX_REPORT = 4000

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
        return {
            actions = salvaged_actions,
            note = salvage_note(candidate)
        }
    end

    return nil, "bot.json_invalid"
end

local call_llm = function (provider, slug, system, messages, thinking)
    local req, start_err = llm.start(provider, slug, system, messages, thinking)

    if not req then
        return nil, nil, start_err
    end

    req.input_bytes = 0

    for i = 1, #messages do
        local content = messages[i].content

        if type(content) == "string" then
            req.input_bytes = req.input_bytes + #content
        end
    end

    req.input_bytes = req.input_bytes + #system

    local res, http_err = llm.execute(req)

    if not res then
        return nil, req.input_bytes, http_err or "ai.request_failed"
    end

    if type(res.status) ~= "number" or res.status >= 400 then
        return nil, req.input_bytes, "ai.provider_error"
    end

    local text, parse_err = llm.parse(provider.parser, res.status, res.body)

    if not text then
        return nil, req.input_bytes, parse_err
    end

    if type(text) ~= "string" or text == "" then
        return nil, req.input_bytes, "ai.empty_response"
    end

    return text, req.input_bytes, nil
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

local run_bot = function (bot)
    if not bots_store.set_busy(bot.id) then
        logs:write("warning", string.format(
            "[services/bots/runner.lua] Бот уже выполняет тик. bot_id: %d", bot.id))
        return false, "bots.busy"
    end

    local tick_at = os.time()
    local error_text = nil
    local status_text = "ok"

    local finish = function (last_turn, status, error)
        bots_store.set_run_result(bot.id, last_turn, status, error)
        bots_store.clear_busy(bot.id)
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

        local system = states_prompt.system
        local thinking = type(bot.thinking) == "string" and bot.thinking or nil
        local messages = {}
        local last_turn = type(bot.last_turn) == "string" and bot.last_turn or "This is your first tick."
        local notes = type(bot.notes) == "string" and bot.notes ~= "" and sanitize(bot.notes) or "none"
        local did = {}

        local add_did = function (lines, label)
            if type(lines) ~= "table" then
                return
            end

            for i = 1, #lines do
                if #did < MAX_DID then
                    did[#did + 1] = label .. " " .. lines[i]
                end
            end
        end

        local context, newest_global_id, read_ids = bots_context.build(bot.user_id, bot.chat_seen_id or 0, true)

        if not context then
            fail("context_failed", newest_global_id or "bots.context_failed")
        end

        local context_json, encode_err = bots_context.encode(context)

        if not context_json then
            fail("context_failed", encode_err)
        end

        local memory = nil
        local stage1_raw = nil

        do
            messages[#messages + 1] = {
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

            local raw, input_bytes, llm_err = call_llm(provider, bot.model_slug, system, messages, thinking)

            if not raw then
                fail("llm_error", llm_err)
            end

            stage1_raw = raw
            messages[#messages + 1] = { role = "assistant", content = raw }

            bots_store.log_add(bot.id, tick_at, 1, "ai", trim(raw, 4000))

            local parsed, parse_err = extract_json(raw)

            if not parsed then
                fail("parse_error", parse_err)
            end

            if read_ids then
                bots_context.mark_read_all(bot.user_id, read_ids)
            end

            if newest_global_id then
                bots_store.set_chat_seen(bot.id, newest_global_id)
                newest_global_id = nil
            end

            memory = type(parsed.note) == "string" and parsed.note or nil

            local results, summary = bots_executor.execute(bot.user_id, parsed.actions, "stage 1")
            local report = build_report(results, summary)

            add_did(results, "s1:")
            bots_store.log_add(bot.id, tick_at, 1, "actions", report)
            bots_store.log_add(bot.id, tick_at, 1, "info", string.format(
                "%s, промт: %d байт, ответ: %d байт", summary, input_bytes, #raw))

            local status_now, status_err = bots_context.status(bot.user_id)

            if not status_now then
                status_now = {}
            end

            local ok_status, encoded_status = pcall(cjson.encode, status_now)

            messages[#messages + 1] = {
                role = "user",
                content = table.concat({
                    "EXECUTION REPORT (stage 1):",
                    report,
                    "",
                    "STATUS NOW (JSON):",
                    ok_status and encoded_status or "{}",
                    "",
                    "QUESTS DONE (claim them with claim_quest):",
                    tostring(quest_done_ids(bot.user_id)),
                    "",
                    "STAGE 2 of 3: fix errors, claim finished quests, continue your plan. Output your JSON."
                }, "\n")
            }
        end

        do
            local raw, input_bytes, llm_err = call_llm(provider, bot.model_slug, system, messages, thinking)

            if not raw then
                logs:write("warning", string.format(
                    "[services/bots/runner.lua] Ошибка этапа 2 бота. bot_id: %d, ошибка: %s",
                        bot.id, tostring(llm_err)))
                fail("llm_error", "stage2: " .. tostring(llm_err))
            end

            messages[#messages + 1] = { role = "assistant", content = raw }

            bots_store.log_add(bot.id, tick_at, 2, "ai", trim(raw, 4000))

            local parsed, parse_err = extract_json(raw)

            if parsed then
                if type(parsed.note) == "string" and parsed.note ~= "" then
                    memory = parsed.note
                end

                local results, summary = bots_executor.execute(bot.user_id, parsed.actions, "stage 2")
                local report = build_report(results, summary)

                add_did(results, "s2:")
                bots_store.log_add(bot.id, tick_at, 2, "actions", report)
                bots_store.log_add(bot.id, tick_at, 2, "info", string.format(
                    "%s, промт: %d байт, ответ: %d байт", summary, input_bytes, #raw))

                local status_now, status_err = bots_context.status(bot.user_id)

                if not status_now then
                    status_now = {}
                end

                local ok_status, encoded_status = pcall(cjson.encode, status_now)

                messages[#messages + 1] = {
                    role = "user",
                    content = table.concat({
                        "EXECUTION REPORT (stage 2):",
                        report,
                        "",
                        "FINAL STATUS (JSON):",
                        ok_status and encoded_status or "{}",
                        "",
                        "STAGE 3 of 3: issue last actions if needed (may be none). You MUST write \"note\" - short memory for your next tick (goals, threats, friends, unfinished plans, max ~700 chars)."
                    }, "\n")
                }
            else
                bots_store.log_add(bot.id, tick_at, 2, "error", tostring(parse_err))
                fail("parse_error", "stage2: " .. tostring(parse_err))
            end
        end

        do
            local raw, input_bytes, llm_err = call_llm(provider, bot.model_slug, system, messages, thinking)

            if not raw then
                logs:write("warning", string.format(
                    "[services/bots/runner.lua] Ошибка этапа 3 бота. bot_id: %d, ошибка: %s",
                        bot.id, tostring(llm_err)))
                fail("llm_error", "stage3: " .. tostring(llm_err))
            end

            bots_store.log_add(bot.id, tick_at, 3, "ai", trim(raw, 4000))

            local parsed, parse_err = extract_json(raw)

            if parsed then
                if type(parsed.note) == "string" and parsed.note ~= "" then
                    memory = parsed.note
                end

                local results, summary = bots_executor.execute(bot.user_id, parsed.actions, "stage 3")
                local report = build_report(results, summary)

                add_did(results, "s3:")
                bots_store.log_add(bot.id, tick_at, 3, "actions", report)
                bots_store.log_add(bot.id, tick_at, 3, "info", string.format(
                    "%s, промт: %d байт, ответ: %d байт", summary, input_bytes, #raw))
            else
                bots_store.log_add(bot.id, tick_at, 3, "error", tostring(parse_err))
            end
        end

        if type(memory) ~= "string" or memory == "" then
            memory = type(stage1_raw) == "string" and "no note written" or "no note"
        end

        local final_status, final_err = bots_context.status(bot.user_id)

        if not final_status then
            final_status = {}
        end

        local turn = {
            t = tick_at,
            did = did,
            status = final_status,
            note = trim(sanitize(memory), MAX_NOTE)
        }

        local ok_turn, turn_json = pcall(cjson.encode, turn)

        if not ok_turn then
            turn_json = cjson.encode({ t = tick_at, note = "turn encode failed" })
        end

        finish(turn_json, "ok", nil)
    end)

    if not ok_check then
        error_text = tostring(check_err)
        logs:write("error", string.format(
            "[services/bots/runner.lua] Тик бота завершился ошибкой. bot_id: %d, ошибка: %s",
                bot.id, error_text))
        bots_store.log_add(bot.id, tick_at, 0, "error", trim(error_text, 2000))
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

local exports = {}

exports.run_bot = run_bot
exports.spawn_run = spawn_run
exports.extract_json = extract_json

return exports