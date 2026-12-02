-- game/services/bots/runner/run_stages.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local bots_store_log_add = require("services.bots.store.log_add")
local bots_store_set_chat_seen = require("services.bots.store.set_chat_seen")
local bots_store_save_pending = require("services.bots.store.save_pending")
local bots_context_mark_read_all = require("services.bots.context.mark_read_all")
local bots_context_status = require("services.bots.context.status")
local quests_info = require("services.quests.info")
local bots_runner_constants = require("services.bots.runner.constants")
local bots_runner_call_llm = require("services.bots.runner.call_llm")
local bots_runner_extract_json = require("services.bots.runner.extract_json")
local bots_runner_execute_stage = require("services.bots.runner.execute_stage")

local run_stages = function (bot, ctx, provider, system, thinking, modules_state, deadline)
    if type(bot) ~= "table" or type(bot.id) ~= "number" or type(bot.user_id) ~= "number" then
        logs:write("warning",
            string.format("[services/bots/runner/run_stages.lua] Некорректный объект бота. Тип: %s",
                type(bot)))
        return nil, "bots.bot_invalid"
    end

    if type(ctx) ~= "table" or type(ctx.messages) ~= "table" or type(ctx.did) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/runner/run_stages.lua] Некорректный контекст выполнения. bot_id: %d, Тип: %s",
                bot.id, type(ctx)))
        return nil, "bots.ctx_invalid"
    end

    if type(deadline) ~= "number" then
        logs:write("warning",
            string.format("[services/bots/runner/run_stages.lua] Некорректный deadline. bot_id: %d, Тип: %s",
                bot.id, type(deadline)))
        return nil, "bots.deadline_invalid"
    end

    local tick_at = ctx.tick_at
    local start_stage = ctx.next_stage
    local max_note = bots_runner_constants.max_note
    local max_ai_log = bots_runner_constants.max_ai_log
    local max_report = bots_runner_constants.max_report

    if start_stage <= 1 then
        local raw, input_bytes = bots_runner_call_llm(provider, bot.model_slug, system, ctx.messages, thinking)

        if not raw then
            ctx.fail_status = "llm_error"
            return nil, input_bytes
        end

        ctx.stage1_raw = raw
        ctx.messages[#ctx.messages + 1] = { role = "assistant", content = raw }

        local ai_log = #raw > max_ai_log and (raw:sub(1, max_ai_log) .. "...(обрезано)") or raw
        bots_store_log_add(bot.id, tick_at, 1, "ai", ai_log)

        local parsed, parse_err = bots_runner_extract_json(raw)

        if not parsed then
            ctx.fail_status = "parse_error"
            return nil, parse_err or "bot.json_invalid"
        end

        if parsed.actions ~= nil and type(parsed.actions) ~= "table" then
            logs:write("warning",
                string.format("[services/bots/runner/run_stages.lua] Поле actions не является массивом. bot_id: %d, этап: 1, тип: %s",
                    bot.id, type(parsed.actions)))
            parsed.actions = {}
        end

        if parsed.note ~= nil and type(parsed.note) ~= "string" then
            logs:write("warning",
                string.format("[services/bots/runner/run_stages.lua] Поле note не является строкой. bot_id: %d, этап: 1, тип: %s",
                    bot.id, type(parsed.note)))
            parsed.note = nil
        end

        if ctx.read_ids then
            local ok_read, read_err = pcall(bots_context_mark_read_all, bot.user_id, ctx.read_ids)

            if not ok_read then
                logs:write("error",
                    string.format("[services/bots/runner/run_stages.lua] Не удалось отметить сообщения прочитанными. bot_id: %d, ошибка: %s",
                        bot.id, tostring(read_err)))
            end

            ctx.read_ids = nil
        end

        if ctx.newest_global_id then
            local ok_seen, seen_err = pcall(bots_store_set_chat_seen, bot.id, ctx.newest_global_id)

            if not ok_seen then
                logs:write("error",
                    string.format("[services/bots/runner/run_stages.lua] Не удалось сохранить позицию глобального чата. bot_id: %d, ошибка: %s",
                        bot.id, tostring(seen_err)))
            end

            ctx.newest_global_id = nil
        end

        if type(parsed.note) == "string" and parsed.note ~= "" then
            ctx.memory = #parsed.note > max_note and parsed.note:sub(1, max_note) or parsed.note
        end

        local report = bots_runner_execute_stage(
            bot, tick_at, 1, parsed.actions, modules_state, input_bytes, raw, ctx.did)

        if not report then
            report = "stage 1: executor failed, no results"
        end

        local quests_done = "none"
        local ok_quests, quests, quests_err = pcall(quests_info, bot.user_id)

        if not ok_quests then
            logs:write("error",
                string.format("[services/bots/runner/run_stages.lua] Не удалось получить список выполненных квестов. bot_id: %d, ошибка: %s",
                    bot.id, tostring(quests)))
            quests_done = "unknown"
        elseif not quests then
            quests_done = tostring(quests_err)
        else
            local ids = {}
            local ids_len = 0

            if type(quests.quests) == "table" then
                for i = 1, #quests.quests do
                    if quests.quests[i].done == 1 then
                        ids_len = ids_len + 1
                        ids[ids_len] = quests.quests[i].id
                    end
                end
            end

            if type(quests.daily) == "table" then
                for i = 1, #quests.daily do
                    if quests.daily[i].done == 1 then
                        ids_len = ids_len + 1
                        ids[ids_len] = quests.daily[i].id
                    end
                end
            end

            if ids_len > 0 then
                quests_done = table.concat(ids, ",", 1, ids_len)
            end
        end

        local status_now, status_err = bots_context_status(bot.user_id)

        if not status_now then
            logs:write("warning",
                string.format("[services/bots/runner/run_stages.lua] Не удалось получить статус бота. bot_id: %d, ошибка: %s",
                    bot.id, tostring(status_err)))
            status_now = {}
        end

        local ok_enc, encoded_status = pcall(cjson.encode, status_now)

        if not ok_enc or type(encoded_status) ~= "string" then
            logs:write("error",
                string.format("[services/bots/runner/run_stages.lua] Не удалось закодировать статус бота. bot_id: %d, ошибка: %s",
                    bot.id, tostring(encoded_status)))
            encoded_status = "{}"
        end

        ctx.messages[#ctx.messages + 1] = {
            role = "user",
            content = "EXECUTION REPORT (stage 1):\n" .. report
                .. "\n\nSTATUS NOW (JSON):\n" .. encoded_status
                .. "\n\nQUESTS DONE (claim them with claim_quest):\n" .. quests_done
                .. "\n\nSTAGE 2 of 3: fix errors, claim finished quests, continue your plan. Output your JSON."
        }
    end

    if start_stage <= 1 and os.time() >= deadline then
        local ok_pack, packed = pcall(cjson.encode, {
            tick_at = ctx.tick_at,
            next_stage = 2,
            resumes = (ctx.resumes or 0) + 1,
            messages = ctx.messages,
            memory = ctx.memory,
            did = ctx.did,
            stage1_raw = ctx.stage1_raw
        })

        if not ok_pack or type(packed) ~= "string" then
            logs:write("error",
                string.format("[services/bots/runner/run_stages.lua] Не удалось упаковать состояние тика бота. bot_id: %d, этап: 2, ошибка: %s",
                    bot.id, tostring(packed)))
            ctx.fail_status = "pending_save_failed"
            return nil, "bots.pending_invalid"
        end

        local saved, save_err = bots_store_save_pending(bot.id, ctx.tick_at, 2, packed)

        if not saved then
            logs:write("error",
                string.format("[services/bots/runner/run_stages.lua] Не удалось сохранить этап бота. bot_id: %d, этап: 2, ошибка: %s",
                    bot.id, tostring(save_err)))
            ctx.fail_status = "pending_save_failed"
            return nil, save_err
        end

        ctx.next_stage = 2
        return "paused"
    end

    if start_stage <= 2 then
        local raw, input_bytes = bots_runner_call_llm(provider, bot.model_slug, system, ctx.messages, thinking)

        if not raw then
            logs:write("warning",
                string.format("[services/bots/runner/run_stages.lua] Ошибка этапа 2 бота. bot_id: %d, ошибка: %s",
                    bot.id, tostring(input_bytes)))
            ctx.fail_status = "llm_error"
            return nil, "stage2: " .. tostring(input_bytes)
        end

        ctx.messages[#ctx.messages + 1] = { role = "assistant", content = raw }

        local ai_log = #raw > max_ai_log and (raw:sub(1, max_ai_log) .. "...(обрезано)") or raw
        bots_store_log_add(bot.id, tick_at, 2, "ai", ai_log)

        local parsed, parse_err = bots_runner_extract_json(raw)

        if not parsed then
            local err_log = tostring(parse_err or "bot.json_invalid")

            if #err_log > max_report then
                err_log = err_log:sub(1, max_report) .. "...(обрезано)"
            end

            bots_store_log_add(bot.id, tick_at, 2, "error", err_log)
            ctx.fail_status = "parse_error"
            return nil, "stage2: " .. err_log
        end

        if parsed.actions ~= nil and type(parsed.actions) ~= "table" then
            logs:write("warning",
                string.format("[services/bots/runner/run_stages.lua] Поле actions не является массивом. bot_id: %d, этап: 2, тип: %s",
                    bot.id, type(parsed.actions)))
            parsed.actions = {}
        end

        if parsed.note ~= nil and type(parsed.note) ~= "string" then
            logs:write("warning",
                string.format("[services/bots/runner/run_stages.lua] Поле note не является строкой. bot_id: %d, этап: 2, тип: %s",
                    bot.id, type(parsed.note)))
            parsed.note = nil
        end

        if type(parsed.note) == "string" and parsed.note ~= "" then
            ctx.memory = #parsed.note > max_note and parsed.note:sub(1, max_note) or parsed.note
        end

        local report = bots_runner_execute_stage(
            bot, tick_at, 2, parsed.actions, modules_state, input_bytes, raw, ctx.did)

        if not report then
            report = "stage 2: executor failed, no results"
        end

        local status_now, status_err = bots_context_status(bot.user_id)

        if not status_now then
            logs:write("warning",
                string.format("[services/bots/runner/run_stages.lua] Не удалось получить статус бота. bot_id: %d, ошибка: %s",
                    bot.id, tostring(status_err)))
            status_now = {}
        end

        local ok_enc, encoded_status = pcall(cjson.encode, status_now)

        if not ok_enc or type(encoded_status) ~= "string" then
            logs:write("error",
                string.format("[services/bots/runner/run_stages.lua] Не удалось закодировать статус бота. bot_id: %d, ошибка: %s",
                    bot.id, tostring(encoded_status)))
            encoded_status = "{}"
        end

        ctx.messages[#ctx.messages + 1] = {
            role = "user",
            content = "EXECUTION REPORT (stage 2):\n" .. report
                .. "\n\nFINAL STATUS (JSON):\n" .. encoded_status
                .. '\n\nSTAGE 3 of 3: issue last actions if needed (may be none). You MUST write "note" - short memory for your next tick (goals, threats, friends, unfinished plans, max ~700 chars).'
        }
    end

    if start_stage <= 2 and os.time() >= deadline then
        local ok_pack, packed = pcall(cjson.encode, {
            tick_at = ctx.tick_at,
            next_stage = 3,
            resumes = (ctx.resumes or 0) + 1,
            messages = ctx.messages,
            memory = ctx.memory,
            did = ctx.did,
            stage1_raw = ctx.stage1_raw
        })

        if not ok_pack or type(packed) ~= "string" then
            logs:write("error",
                string.format("[services/bots/runner/run_stages.lua] Не удалось упаковать состояние тика бота. bot_id: %d, этап: 3, ошибка: %s",
                    bot.id, tostring(packed)))
            ctx.fail_status = "pending_save_failed"
            return nil, "bots.pending_invalid"
        end

        local saved, save_err = bots_store_save_pending(bot.id, ctx.tick_at, 3, packed)

        if not saved then
            logs:write("error",
                string.format("[services/bots/runner/run_stages.lua] Не удалось сохранить этап бота. bot_id: %d, этап: 3, ошибка: %s",
                    bot.id, tostring(save_err)))
            ctx.fail_status = "pending_save_failed"
            return nil, save_err
        end

        ctx.next_stage = 3
        return "paused"
    end

    local raw, input_bytes = bots_runner_call_llm(provider, bot.model_slug, system, ctx.messages, thinking)

    if not raw then
        logs:write("warning",
            string.format("[services/bots/runner/run_stages.lua] Ошибка этапа 3 бота. bot_id: %d, ошибка: %s",
                bot.id, tostring(input_bytes)))
        ctx.fail_status = "llm_error"
        return nil, "stage3: " .. tostring(input_bytes)
    end

    local ai_log = #raw > max_ai_log and (raw:sub(1, max_ai_log) .. "...(обрезано)") or raw
    bots_store_log_add(bot.id, tick_at, 3, "ai", ai_log)

    local parsed, parse_err = bots_runner_extract_json(raw)

    if not parsed then
        local err_log = tostring(parse_err or "bot.json_invalid")

        if #err_log > max_report then
            err_log = err_log:sub(1, max_report) .. "...(обрезано)"
        end

        bots_store_log_add(bot.id, tick_at, 3, "error", err_log)
    else
        if parsed.actions ~= nil and type(parsed.actions) ~= "table" then
            logs:write("warning",
                string.format("[services/bots/runner/run_stages.lua] Поле actions не является массивом. bot_id: %d, этап: 3, тип: %s",
                    bot.id, type(parsed.actions)))
            parsed.actions = {}
        end

        if parsed.note ~= nil and type(parsed.note) ~= "string" then
            logs:write("warning",
                string.format("[services/bots/runner/run_stages.lua] Поле note не является строкой. bot_id: %d, этап: 3, тип: %s",
                    bot.id, type(parsed.note)))
            parsed.note = nil
        end

        if type(parsed.note) == "string" and parsed.note ~= "" then
            ctx.memory = #parsed.note > max_note and parsed.note:sub(1, max_note) or parsed.note
        end

        bots_runner_execute_stage(bot, tick_at, 3, parsed.actions, modules_state, input_bytes, raw, ctx.did)
    end

    return "done"
end

return run_stages