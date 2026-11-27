-- game/services/ai/prompt.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local states_prompt = require("states.ai.prompt")
local states_limit = require("states.ai.limit")

local DATA_PREFIX = "Player data (JSON): "
local HISTORY_LIMIT = 200

local load_history = function (conversation_id)
    local stmt, err = sqlite:prepare([[
        SELECT id, sender_id, body, data
        FROM messages
        WHERE conversation_id = ?
        ORDER BY id DESC
        LIMIT ?
    ]])

    if not stmt then
        logs:write("error", string.format(
            "[services/ai/prompt.lua] Не удалось подготовить запрос истории. conversation_id: %d, ошибка: %s",
                conversation_id, tostring(err or sqlite:errmsg())))
        return nil, "ai.prompt_failed"
    end

    stmt:bind_values(conversation_id, HISTORY_LIMIT)

    local rows = {}
    local n = 0

    for row in stmt:nrows() do
        n = n + 1
        rows[n] = row
    end

    return rows, n
end

local build = function (conversation_id, user_id, include_userdata, snapshot_json)
    if type(conversation_id) ~= "number" or conversation_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/ai/prompt.lua] Некорректный id диалога. conversation_id: %s",
                tostring(conversation_id)))
        return nil, "ai.prompt_failed"
    end

    local rows, count = load_history(conversation_id)

    if not rows then
        return nil, "ai.prompt_failed"
    end

    local system = states_prompt.system
    local used = #system
    local parts = {}

    for i = 1, count do
        local row = rows[i]
        local body = row.body

        if type(body) ~= "string" or body == "" then
            body = ""
        end

        local cost = #body + 8
        local data_block = nil

        if include_userdata and row.sender_id == user_id and type(row.data) == "string" and row.data ~= "" then
            data_block = DATA_PREFIX .. row.data
            cost = cost + #data_block + 8
        end

        if #parts > 0 and used + cost > states_limit.context then
            break
        end

        used = used + cost

        if data_block then
            parts[#parts + 1] = { role = "user", content = data_block }
        end

        if row.sender_id == user_id then
            parts[#parts + 1] = { role = "user", content = body }
        else
            parts[#parts + 1] = { role = "assistant", content = body }
        end
    end

    local messages = {}

    for i = #parts, 1, -1 do
        messages[#messages + 1] = parts[i]
    end

    return {
        system = system,
        messages = messages,
        bytes = used
    }
end

local exports = {}

exports.build = build

return exports