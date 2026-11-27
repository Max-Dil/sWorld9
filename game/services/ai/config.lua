-- game/services/ai/config.lua
local logs = require("luhtp.logs")
local config = require("libs.config")
local cjson = require("cjson")

local list = {}

local build = function ()
    local raw = config.get("AI_PROVIDERS")

    if type(raw) ~= "string" or raw == "" then
        logs:write("warning",
            "[services/ai/config.lua] AI_PROVIDERS не задан в .env, модуль ИИ отключен")
        return {}
    end

    local providers = {}
    local index = 0

    for name in raw:gmatch("[^,%s]+") do
        local upper = name:upper()
        local url = config.get("AI_PROVIDER_" .. upper .. "_URL")
        local key = config.get("AI_PROVIDER_" .. upper .. "_KEY")
        local parser = config.get("AI_PROVIDER_" .. upper .. "_PARSER") or "openai"

        if type(url) ~= "string" or url == "" then
            logs:write("warning", string.format(
                "[services/ai/config.lua] Провайдер %s пропущен: нет AI_PROVIDER_%s_URL", name, upper))
        elseif type(key) ~= "string" or key == "" then
            logs:write("warning", string.format(
                "[services/ai/config.lua] Провайдер %s пропущен: нет AI_PROVIDER_%s_KEY", name, upper))
        elseif parser ~= "openai" and parser ~= "anthropic" then
            logs:write("warning", string.format(
                "[services/ai/config.lua] Провайдер %s пропущен: неизвестный парсер %s", name, tostring(parser)))
        else
            local max_tokens = config.get_number("AI_PROVIDER_" .. upper .. "_MAX_TOKENS")
            local extra = nil
            local extra_raw = config.get("AI_PROVIDER_" .. upper .. "_BODY_EXTRA")

            if type(extra_raw) == "string" and extra_raw ~= "" then
                local ok_extra, decoded = pcall(cjson.decode, extra_raw)

                if ok_extra and type(decoded) == "table" then
                    extra = decoded
                else
                    logs:write("warning", string.format(
                        "[services/ai/config.lua] Провайдер %s: некорректный JSON в AI_PROVIDER_%s_BODY_EXTRA",
                            name, upper))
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

    return providers
end

local get = function (name)
    if next(list) == nil then
        list = build()
    end

    if type(name) ~= "string" then
        return nil
    end

    return list[name]
end

local all = function ()
    if next(list) == nil then
        list = build()
    end

    return list
end

local first = function ()
    local providers = all()

    if providers[1] then
        return providers[1].name
    end

    return nil
end

local exports = {}

exports.get = get
exports.all = all
exports.first = first

return exports