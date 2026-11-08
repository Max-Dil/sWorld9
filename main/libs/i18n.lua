-- main/libs/i18n.lua
local config = require("libs.config")

local type = type
local pairs = pairs
local tostring = tostring
local load_fn = loadstring or load
local byte = string.byte
local sub = string.sub
local find = string.find
local format = string.format
local gsub = string.gsub
local concat = table.concat

local ok_new, table_new = pcall(require, "table.new")
if not ok_new then
    table_new = function() return {} end
end

local raw_locales = {
    ru = require("locales.ru"),
    en = require("locales.en"),
}

local default = config.get("I18N_DEFAULT_LOCALE")
if not raw_locales[default] then
    default = "ru"
end

local function compile_template(text)
    if type(text) ~= "string" or not find(text, "%{(%w+)%}") then
        return nil
    end

    local parts = {}
    local vars = {}
    local var_list = {}
    local var_count = 0
    local last_pos = 1

    while true do
        local s, e, name = find(text, "%{(%w+)%}", last_pos)
        if not s then
            if last_pos <= #text then
                parts[#parts + 1] = format("%q", sub(text, last_pos))
            end
            break
        end

        if s > last_pos then
            parts[#parts + 1] = format("%q", sub(text, last_pos, s - 1))
        end

        local var_id = vars[name]
        if not var_id then
            var_count = var_count + 1
            if var_count > 150 then
                return nil
            end
            var_id = "v" .. var_count
            vars[name] = var_id
            var_list[var_count] = name
        end

        parts[#parts + 1] = var_id
        last_pos = e + 1
    end

    local code = { "local tostring = ...\nreturn function(p)\n" }
    for i = 1, var_count do
        local name = var_list[i]
        local var_id = vars[name]
        code[#code + 1] = format(
            "local %s = p[%q]; %s = %s == nil and \"\" or tostring(%s)\n",
            var_id, name, var_id, var_id, var_id
        )
    end
    code[#code + 1] = "return " .. concat(parts, " .. ") .. "\nend"

    local chunk = load_fn(concat(code), "=i18n_tpl")
    if not chunk then
        return nil
    end

    return chunk(tostring)
end

local function interpolate_fallback(text, params)
    return (gsub(text, "%{(%w+)%}", function(name)
        local value = params[name]
        if value == nil then
            return ""
        end
        return tostring(value)
    end))
end

local supported_langs = {}
local translators = {}
local default_raw = raw_locales[default]

for lang, dict in pairs(raw_locales) do
    supported_langs[lang] = true

    local merged_static = {}
    local merged_compiled = {}

    for k, v in pairs(default_raw) do
        merged_static[k] = v
        merged_compiled[k] = compile_template(v)
    end

    if dict ~= default_raw then
        for k, v in pairs(dict) do
            merged_static[k] = v
            merged_compiled[k] = compile_template(v)
        end
    end

    translators[lang] = function(key, params)
        if not params then
            return merged_static[key] or key
        end

        local fn = merged_compiled[key]
        if fn then
            return fn(params)
        end

        local text = merged_static[key]
        if text then
            if type(text) == "string" and find(text, "%{(%w+)%}") then
                return interpolate_fallback(text, params)
            end
            return text
        end

        return interpolate_fallback(key, params)
    end
end

local default_translator = translators[default]

local CACHE_LIMIT = 256
local cache = table_new(0, CACHE_LIMIT)
cache[""] = default
local cache_size = 1

local function is_space(b)
    return b == 32 or (b >= 9 and b <= 13)
end

local function is_alpha(b)
    return (b >= 65 and b <= 90) or (b >= 97 and b <= 122)
end

local function from_header(value)
    if type(value) ~= "string" then
        return default
    end

    local cached = cache[value]
    if cached then
        return cached
    end

    local best_lang = nil
    local best_q = 0
    local len = #value
    local pos = 1

    while pos <= len do
        local sep = find(value, ",", pos, true)
        local item_end = sep and (sep - 1) or len

        local p = pos
        while p <= item_end and is_space(byte(value, p)) do
            p = p + 1
        end

        local lang_start = p
        while p <= item_end and is_alpha(byte(value, p)) do
            p = p + 1
        end

        if p > lang_start then
            local lang = sub(value, lang_start, p - 1)

            if supported_langs[lang] then
                local q_sep = p
                while q_sep <= item_end and byte(value, q_sep) ~= 59 do
                    q_sep = q_sep + 1
                end

                local q = 1

                if q_sep <= item_end then
                    q = 0
                    local i = q_sep + 1
                    while i <= item_end do
                        if byte(value, i) == 113 then
                            local j = i + 1
                            while j <= item_end and is_space(byte(value, j)) do
                                j = j + 1
                            end
                            if j <= item_end and byte(value, j) == 61 then
                                j = j + 1
                                while j <= item_end and is_space(byte(value, j)) do
                                    j = j + 1
                                end

                                local num_start = j
                                local num = 0
                                local div = 1
                                local seen_dot = false
                                local valid = true

                                while j <= item_end do
                                    local b = byte(value, j)
                                    if b >= 48 and b <= 57 then
                                        num = num * 10 + (b - 48)
                                        if seen_dot then
                                            div = div * 10
                                        end
                                        j = j + 1
                                    elseif b == 46 then
                                        if seen_dot then
                                            valid = false
                                        end
                                        seen_dot = true
                                        j = j + 1
                                    else
                                        break
                                    end
                                end

                                if j > num_start then
                                    if valid and not (seen_dot and j == num_start + 1) then
                                        q = num / div
                                    end
                                    break
                                end
                            end
                        end
                        i = i + 1
                    end
                end

                if q > best_q then
                    best_lang = lang
                    best_q = q
                end
            end
        end

        pos = item_end + 2
    end

    local lang = best_lang or default

    if cache_size >= CACHE_LIMIT then
        cache = table_new(0, CACHE_LIMIT)
        cache[""] = default
        cache_size = 1
    end
    cache[value] = lang
    cache_size = cache_size + 1

    return lang
end

local function t(lang, key, params)
    return (translators[lang] or default_translator)(key, params)
end

local function translator(lang)
    return translators[lang] or default_translator
end

local function locale(req)
    local headers = req.headers
    if not headers then
        return default
    end
    return from_header(headers["accept-language"])
end

return {
    default = default,
    t = t,
    translator = translator,
    from_header = from_header,
    locale = locale,
}