-- game/services/ai/llm/execute.lua
local logs = require("luhtp.logs")
local httpc = require("httpc")
local constants = require("services.ai.llm.constants")
local ai_limiter_acquire = require("services.ai.limiter.acquire")
local ai_limiter_release = require("services.ai.limiter.release")

local execute = function (req)
    if type(req) ~= "table" or type(req.opts) ~= "table" then
        logs:write("error", "[services/ai/llm/execute.lua] Некорректный запрос к провайдеру")
        return nil, "ai.request_failed"
    end

    local slot, slot_err = ai_limiter_acquire()

    if not slot then
        logs:write("error",
            string.format("[services/ai/llm/execute.lua] Не удалось получить слот в очереди. req_id: %s, ошибка: %s",
                tostring(req.id), tostring(slot_err)))
        return nil, slot_err or "ai.request_failed"
    end

    local ok, res, err = pcall(httpc.request, req.opts)

    ai_limiter_release()

    if not ok then
        logs:write("error",
            string.format("[services/ai/llm/execute.lua] Исключение при запросе к провайдеру. req_id: %s, ошибка: %s",
                tostring(req.id), tostring(res)))
        return nil, "ai.request_failed"
    end

    if not res then
        logs:write("error",
            string.format("[services/ai/llm/execute.lua] Запрос к провайдеру не выполнен. req_id: %s, ошибка: %s",
                tostring(req.id), tostring(err)))
        return nil, "ai.request_failed"
    end

    if type(res.status) ~= "number" or res.status >= 400 then
        local snippet = type(res.body) == "string" and string.sub(res.body, 1, constants.error_snippet_length) or ""
        logs:write("error",
            string.format("[services/ai/llm/execute.lua] Провайдер вернул ошибку. req_id: %s, статус: %s, ответ: %s",
                tostring(req.id), tostring(res.status), snippet))
    else
        logs:write("info",
            string.format("[services/ai/llm/execute.lua] Ответ провайдера получен. req_id: %s, статус: %d, байт: %d",
                tostring(req.id), res.status, type(res.body) == "string" and #res.body or 0))
    end

    return res
end

return execute