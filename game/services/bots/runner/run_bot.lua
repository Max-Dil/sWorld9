-- game/services/bots/runner/run_bot.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local ai_config_first = require("services.ai.config.first")
local ai_config_get = require("services.ai.config.get")
local states_provider = require("states.ai.provider")
local states_prompt = require("states.bots.prompt")
local bots_store_set_busy = require("services.bots.store.set_busy")
local bots_store_get_pending = require("services.bots.store.get_pending")
local bots_store_clear_pending = require("services.bots.store.clear_pending")
local bots_store_clear_busy = require("services.bots.store.clear_busy")
local bots_store_set_status = require("services.bots.store.set_status")
local bots_store_log_add = require("services.bots.store.log_add")
local bots_store_set_run_result = require("services.bots.store.set_run_result")
local bots_config = require("services.bots.config")
local bots_modules = require("services.bots.modules.init")
local bots_sanitize = require("services.bots.sanitize")
local bots_context_build = require("services.bots.context.build")
local bots_context_encode = require("services.bots.context.encode")
local bots_context_status = require("services.bots.context.status")
local user_get = require("services.user.get")
local spawn_spawn = require("services.grid.spawn.spawn")
local bots_runner_constants = require("services.bots.runner.constants")
local bots_runner_run_stages = require("services.bots.runner.run_stages")
local bots_runner_resume_run = require("services.bots.runner.resume_run")

local run_bot = function (bot)
    if type(bot) ~= "table" or type(bot.id) ~= "number" or type(bot.user_id) ~= "number" then
        logs:write("warning",
            string.format("[services/bots/runner/run_bot.lua] Некорректный объект бота. Тип: %s",
                type(bot)))
        return nil, "bots.bot_invalid"
    end

    if not bots_store_set_busy(bot.id) then
        logs:write("warning",
            string.format("[services/bots/runner/run_bot.lua] Бот уже выполняет тик. bot_id: %d",
                bot.id))
        return nil, "bots.busy"
    end

    local started_at = os.time()
    local status_text = "ok"
    local error_text
    local paused = false
    local ctx

    local user, user_err = user_get(bot.user_id)

    if not user then
        status_text = "user_missing"
        error_text = user_err or "common.player_not_found"
    elseif type(user.count_cells) ~= "number" or user.count_cells <= 0 then
        local spawned, released, spawn_err = spawn_spawn(bot.user_id, "en")

        if not spawned then
            logs:write("error",
                string.format("[services/bots/runner/run_bot.lua] Спавн бота не выполнен. user_id: %d, ошибка: %s",
                    bot.user_id, tostring(released)))
            status_text = "user_missing"
            error_text = released or spawn_err or "bots.spawn_failed"
        else
            logs:write("info",
                string.format("[services/bots/runner/run_bot.lua] Бот заспавнен. user_id: %d, освобождено клеток: %d",
                    bot.user_id, type(released) == "table" and #released or 0))
            user, user_err = user_get(bot.user_id)

            if not user then
                status_text = "user_missing"
                error_text = user_err or "common.player_not_found"
            end
        end
    end

    local provider

    if not error_text then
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
            local first = ai_config_first()

            if first then
                provider_name = first
            end
        end

        if provider_name ~= "" then
            provider = ai_config_get(provider_name)
        end

        if not provider then
            status_text = "provider_missing"
            error_text = "bots.provider_missing"
        end
    end

    if not error_text then
        local modules_state = bots_modules.decode(bot.modules)
        local modules_prompt = bots_modules.prompt(modules_state)
        local system = modules_prompt ~= "" and (states_prompt.system .. " " .. modules_prompt) or states_prompt.system
        local thinking = type(bot.thinking) == "string" and bot.thinking or nil

        local pending = bots_store_get_pending(bot.id)
        local snapshot

        if pending then
            local next_stage = pending.next_stage

            if type(next_stage) ~= "number" or next_stage % 1 ~= 0 or (next_stage ~= 2 and next_stage ~= 3) then
                logs:write("warning",
                    string.format("[services/bots/runner/run_bot.lua] Некорректный номер сохранённого этапа бота, запись удалена. bot_id: %d, этап: %s",
                        bot.id, tostring(next_stage)))
                bots_store_clear_pending(bot.id)
            else
                local raw_pending = pending.data
                local valid_snap

                if type(raw_pending) == "string" and raw_pending ~= "" then
                    local dec_ok, decoded = pcall(cjson.decode, raw_pending)

                    if dec_ok and type(decoded) == "table"
                        and type(decoded.tick_at) == "number" and decoded.tick_at % 1 == 0
                        and (decoded.next_stage == 2 or decoded.next_stage == 3)
                        and type(decoded.messages) == "table" and #decoded.messages > 0
                        and type(decoded.did) == "table"
                        and (decoded.memory == nil or type(decoded.memory) == "string")
                        and (decoded.stage1_raw == nil or type(decoded.stage1_raw) == "string")
                        and (decoded.resumes == nil or (type(decoded.resumes) == "number" and decoded.resumes % 1 == 0)) then
                        local msgs_ok = true

                        for i = 1, #decoded.messages do
                            local message = decoded.messages[i]

                            if type(message) ~= "table" or type(message.role) ~= "string"
                                or type(message.content) ~= "string" then
                                msgs_ok = false
                                break
                            end
                        end

                        if msgs_ok then
                            valid_snap = decoded
                        end
                    end
                end

                if not valid_snap then
                    logs:write("warning",
                        string.format("[services/bots/runner/run_bot.lua] Сохранённый этап бота повреждён и удалён. bot_id: %d, этап: %d",
                            bot.id, next_stage))
                    bots_store_clear_pending(bot.id)
                else
                    local age = os.time() - valid_snap.tick_at
                    local max_age = math.max(bots_config.interval_seconds() * 4, bots_config.budget_seconds() * 2)
                    local resumes = valid_snap.resumes or 0

                    if age < 0 or age > max_age then
                        logs:write("warning",
                            string.format("[services/bots/runner/run_bot.lua] Сохранённый этап бота устарел и удалён. bot_id: %d, этап: %d, возраст: %d с",
                                bot.id, next_stage, age))
                        bots_store_clear_pending(bot.id)
                    elseif resumes > bots_runner_constants.max_resumes then
                        logs:write("warning",
                            string.format("[services/bots/runner/run_bot.lua] Сохранённый этап бота превысил лимит продолжений и удалён. bot_id: %d, этап: %d, продолжений: %d",
                                bot.id, next_stage, resumes))
                        bots_store_clear_pending(bot.id)
                    else
                        valid_snap.next_stage = next_stage
                        valid_snap.resumes = resumes
                        snapshot = valid_snap
                    end
                end
            end
        end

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

            logs:write("info",
                string.format("[services/bots/runner/run_bot.lua] Тик бота продолжен с сохранённого этапа. bot_id: %d, этап: %d",
                    bot.id, ctx.next_stage))
        else
            local last_turn = type(bot.last_turn) == "string" and bot.last_turn or "This is your first tick."
            local notes = type(bot.notes) == "string" and bot.notes ~= "" and bots_sanitize(bot.notes) or "none"

            local ok_ctx, context, newest_global_id, read_ids = pcall(
                bots_context_build, bot.user_id, bot.chat_seen_id or 0, true, modules_state)

            if not ok_ctx then
                status_text = "context_failed"
                error_text = tostring(context)
            elseif not context then
                status_text = "context_failed"
                error_text = newest_global_id or "bots.context_failed"
            else
                local context_json, encode_err = bots_context_encode(context)

                if not context_json then
                    status_text = "context_failed"
                    error_text = encode_err or "bots.context_failed"
                else
                    ctx = {
                        bot = bot,
                        tick_at = started_at,
                        messages = {
                            {
                                role = "user",
                                content = "PREVIOUS TURN (your memory):\n" .. last_turn
                                    .. "\n\nCURRENT SITUATION (JSON):\n" .. context_json
                                    .. "\n\nADMIN NOTES (operator hints, high priority):\n" .. notes
                                    .. "\n\nSTAGE 1 of 3: analyze the situation and output your JSON now."
                            }
                        },
                        memory = nil,
                        did = {},
                        stage1_raw = nil,
                        next_stage = 1,
                        newest_global_id = newest_global_id,
                        read_ids = read_ids
                    }
                end
            end
        end

        if not error_text then
            local deadline = started_at + bots_config.budget_seconds()
            local ok_run, stage_res, stage_err = pcall(
                bots_runner_run_stages, bot, ctx, provider, system, thinking, modules_state, deadline)

            if not ok_run then
                status_text = "failed"
                error_text = tostring(stage_res)
            elseif stage_res == "paused" then
                paused = true
            elseif not stage_res then
                status_text = ctx.fail_status or "failed"
                error_text = stage_err or "bots.stage_failed"
            end
        end
    end

    if paused then
        bots_store_clear_busy(bot.id)

        local ok_status, status_err = pcall(bots_store_set_status, bot.id, "paused", nil)

        if not ok_status then
            logs:write("error",
                string.format("[services/bots/runner/run_bot.lua] Не удалось сохранить паузу тика бота. bot_id: %d, ошибка: %s",
                    bot.id, tostring(status_err)))
        end

        logs:write("warning",
            string.format("[services/bots/runner/run_bot.lua] Тик бота не завершён вовремя, этап сохранён. bot_id: %d, следующий этап: %d",
                bot.id, ctx.next_stage))

        bots_runner_resume_run(bot)
        return true
    end

    if error_text then
        local err_str = tostring(error_text)

        logs:write("error",
            string.format("[services/bots/runner/run_bot.lua] Тик бота завершился ошибкой. bot_id: %d, ошибка: %s",
                bot.id, err_str))

        local err_log = #err_str > bots_runner_constants.max_error_log
            and (err_str:sub(1, bots_runner_constants.max_error_log) .. "...(обрезано)") or err_str

        bots_store_log_add(bot.id, started_at, 0, "error", err_log)
        bots_store_clear_pending(bot.id)

        local ok_save, save_err = pcall(bots_store_set_run_result, bot.id, bot.last_turn, status_text, err_str)

        bots_store_clear_busy(bot.id)

        if not ok_save then
            logs:write("error",
                string.format("[services/bots/runner/run_bot.lua] Ошибка сохранения результата тика бота. bot_id: %d, ошибка: %s",
                    bot.id, tostring(save_err)))
        end

        return nil, err_str
    end

    local memory = ctx.memory

    if type(memory) ~= "string" or memory == "" then
        memory = type(ctx.stage1_raw) == "string" and "no note written" or "no note"
    end

    local clean_note = bots_sanitize(memory)

    if #clean_note > bots_runner_constants.max_note then
        clean_note = clean_note:sub(1, bots_runner_constants.max_note) .. "...(обрезано)"
    end

    local status_now, status_err = bots_context_status(bot.user_id)

    if not status_now then
        logs:write("warning",
            string.format("[services/bots/runner/run_bot.lua] Не удалось получить статус бота. bot_id: %d, ошибка: %s",
                bot.id, tostring(status_err)))
        status_now = {}
    end

    local ok_turn, turn_json = pcall(cjson.encode, {
        t = ctx.tick_at,
        did = ctx.did,
        status = status_now,
        note = clean_note
    })

    if not ok_turn or type(turn_json) ~= "string" then
        logs:write("error",
            string.format("[services/bots/runner/run_bot.lua] Не удалось закодировать итог тика бота. bot_id: %d, ошибка: %s",
                bot.id, tostring(turn_json)))
        turn_json = cjson.encode({ t = ctx.tick_at, note = "turn encode failed" })
    end

    local cleared, clear_err = bots_store_clear_pending(bot.id)

    if not cleared then
        logs:write("error",
            string.format("[services/bots/runner/run_bot.lua] Не удалось очистить этап бота после тика. bot_id: %d, ошибка: %s",
                bot.id, tostring(clear_err)))
    end

    local ok_save, save_err = pcall(bots_store_set_run_result, bot.id, turn_json, "ok", nil)

    bots_store_clear_busy(bot.id)

    if not ok_save then
        logs:write("error",
            string.format("[services/bots/runner/run_bot.lua] Не удалось сохранить результат тика. bot_id: %d, ошибка: %s",
                bot.id, tostring(save_err)))
        return nil, tostring(save_err)
    end

    logs:write("info",
        string.format("[services/bots/runner/run_bot.lua] Тик бота успешно завершён. bot_id: %d",
            bot.id))

    return true
end

return run_bot