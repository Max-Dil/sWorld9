-- game/services/bots/executor/execute.lua
local logs = require("luhtp.logs")
local bots_config = require("services.bots.config")
local bots_sanitize = require("services.bots.sanitize")
local bots_executor_execute_one = require("services.bots.executor.execute_one")

local execute = function (user_id, actions, stage_label, state)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/bots/executor/execute.lua] user_id должен быть целым числом. user_id: %s, Тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    if type(stage_label) ~= "string" or stage_label == "" then
        logs:write("warning",
            string.format("[services/bots/executor/execute.lua] stage_label должен быть непустой строкой. user_id: %d, stage_label: %s, Тип: %s",
                user_id, tostring(stage_label), type(stage_label)))
        return nil, "bot.stage_label_invalid"
    end

    local results = {}
    local results_count = 0
    local ok_count = 0
    local fail_count = 0
    local total = 0

    if type(actions) == "table" then
        total = #actions
    elseif actions ~= nil then
        logs:write("warning",
            string.format("[services/bots/executor/execute.lua] actions не является таблицей. user_id: %d, stage: %s, Тип: %s",
                user_id, stage_label, type(actions)))
    end

    local limit = bots_config.max_actions()

    if total > limit then
        results_count = results_count + 1
        results[results_count] = string.format(
            "TOO MANY ACTIONS (%d given, %d allowed) - extra actions dropped", total, limit)
        total = limit
    end

    local skipped = 0
    local parts = {}

    for i = 1, total do
        local action = actions[i]

        if type(action) ~= "table" then
            skipped = skipped + 1
        else
            local ok, detail = bots_executor_execute_one(user_id, action, state)

            if ok then
                ok_count = ok_count + 1
            else
                fail_count = fail_count + 1
            end

            local parts_count = 0

            for key, value in pairs(action) do
                if type(value) == "string" then
                    parts_count = parts_count + 1
                    parts[parts_count] = key .. "=" .. bots_sanitize(value)
                elseif type(value) == "number" then
                    parts_count = parts_count + 1
                    parts[parts_count] = key .. "=" .. tostring(value)
                end
            end

            local head = table.concat(parts, ",", 1, parts_count)

            if #head > 160 then
                head = head:sub(1, 160)
            end

            results_count = results_count + 1

            if ok then
                if type(detail) == "string" and detail ~= "" and detail ~= "module" then
                    if #detail > 1500 then
                        detail = detail:sub(1, 1500) .. "...(обрезано)"
                    end

                    results[results_count] = head .. " -> ok " .. detail
                else
                    results[results_count] = head .. " -> ok"
                end
            else
                results[results_count] = head .. " -> ERROR " .. tostring(detail)
            end
        end
    end

    if skipped > 0 then
        results_count = results_count + 1
        results[results_count] = string.format("%d malformed entries skipped", skipped)
    end

    local summary = string.format("%s: %d actions, ok %d, failed %d, skipped %d",
        stage_label, total - skipped, ok_count, fail_count, skipped)

    logs:write("info",
        string.format("[services/bots/executor/execute.lua] Выполнены действия бота. user_id: %d, stage: %s, ok: %d, failed: %d, skipped: %d",
            user_id, stage_label, ok_count, fail_count, skipped))

    return results, summary
end

return execute