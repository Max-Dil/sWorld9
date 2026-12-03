-- game/services/ai/config/all.lua
local logs = require("luhtp.logs")
local config = require("libs.config")
local cjson = require("cjson")

local list = nil

local all = function ()
    if list ~= nil then
        return list
    end

    local raw = config.get("AI_PROVIDERS")

    if type(raw) ~= "string" or raw == "" then
        logs:write("warning", "[services/ai/config/all.lua] AI_PROVIDERS не задан в .env, модуль ИИ отключен")
        list = {}
        return list
    end

    local providers = {}
    local index = 0

    for name in raw:gmatch("[^,%s]+") do
        local upper = name:upper()
        local url = config.get("AI_PROVIDER_" .. upper .. "_URL")
        local key = config.get("AI_PROVIDER_" .. upper .. "_KEY")
        local parser = config.get("AI_PROVIDER_" .. upper .. "_PARSER") or "openai"

        if type(url) ~= "string" or url == "" then
            logs:write("warning",
                string.format("[services/ai/config/all.lua] Провайдер пропущен, не задан URL. Name: %s, Env: AI_PROVIDER_%s_URL",
                    name, upper))
        elseif type(key) ~= "string" or key == "" then
            logs:write("warning",
                string.format("[services/ai/config/all.lua] Провайдер пропущен, не задан ключ. Name: %s, Env: AI_PROVIDER_%s_KEY",
                    name, upper))
        elseif parser ~= "openai" and parser ~= "anthropic" then
            logs:write("warning",
                string.format("[services/ai/config/all.lua] Провайдер пропущен, неизвестный парсер. Name: %s, Parser: %s",
                    name, tostring(parser)))
        else
            local max_tokens = config.get_number("AI_PROVIDER_" .. upper .. "_MAX_TOKENS")
            local extra = nil
            local extra_raw = config.get("AI_PROVIDER_" .. upper .. "_BODY_EXTRA")

            if type(extra_raw) == "string" and extra_raw ~= "" then
                local ok_extra, decoded = pcall(cjson.decode, extra_raw)

                if not ok_extra then
                    logs:write("warning",
                        string.format("[services/ai/config/all.lua] Некорректный JSON в дополнительных параметрах провайдера. Name: %s, Env: AI_PROVIDER_%s_BODY_EXTRA, Ошибка: %s",
                            name, upper, tostring(decoded)))
                elseif type(decoded) ~= "table" then
                    logs:write("warning",
                        string.format("[services/ai/config/all.lua] Дополнительные параметры провайдера должны быть JSON-объектом. Name: %s, Env: AI_PROVIDER_%s_BODY_EXTRA, Тип: %s",
                            name, upper, type(decoded)))
                else
                    extra = decoded
                end
            end

            index = index + 1
            providers[index] = {
                name = name,
                url = url,
                key = key,
                parser = parser,
                max_tokens = max_tokens,
                extra = extra
            }
            providers[name] = providers[index]
        end
    end

    list = providers

    logs:write("info",
        string.format("[services/ai/config/all.lua] Загружены провайдеры ИИ. Count: %d",
            index))

    return list
end

return all