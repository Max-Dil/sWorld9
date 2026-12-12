-- main/tools/legal/render.lua
local legal = require("config.legal")
local retention = require("config.retention")

local SOURCES = {
    {
        source = "config/legal/privacy.txt",
        output = "client/privacy.html",
        title = "Политика конфиденциальности sWorld",
        description = "Политика конфиденциальности sWorld: какие персональные данные обрабатываются, цели и основания, сроки хранения, права пользователя, телеметрия капчи.",
        canonical = legal.site_url .. legal.privacy_path
    },
    {
        source = "config/legal/terms.txt",
        output = "client/term.html",
        title = "Условия использования sWorld",
        description = "Условия использования sWorld: регистрация, возрастной порог, правила игры, премиум-статус и порядок возврата средств.",
        canonical = legal.site_url .. legal.terms_path
    }
}

local LABELS = {
    ["operator.name"] = "ФИО оператора",
    ["operator.inn"] = "ИНН оператора",
    ["operator.address"] = "адрес регистрации",
    ["operator.email_privacy"] = "e-mail для вопросов о персональных данных",
    ["operator.email_legal"] = "e-mail для общих вопросов",
    ["operator.dpo"] = "ФИО ответственного за обработку персональных данных",
    ["operator.telegram"] = "Telegram для связи"
}

local CHECKS = {
    {key = "operator.name", min = 5, hint = "не короче 5 символов"},
    {key = "operator.inn", pattern = "^%d%d%d%d%d%d%d%d%d%d%d%d$", hint = "ровно 12 цифр, ИНН физического лица"},
    {key = "operator.address", min = 10, hint = "не короче 10 символов"},
    {key = "operator.email_privacy", pattern = "^[^%s@]+@[^%s@]+%.[%a][%a]+$", hint = "корректный адрес электронной почты"},
    {key = "operator.email_legal", pattern = "^[^%s@]+@[^%s@]+%.[%a][%a]+$", hint = "корректный адрес электронной почты"},
    {key = "operator.dpo", min = 5, hint = "не короче 5 символов"}
}

local tokens = {}

local fill = function ()
    tokens["policy_version"] = legal.policy_version
    tokens["policy_date"] = legal.policy_date
    tokens["age_min"] = tostring(legal.age_min)
    tokens["site_url"] = legal.site_url
    tokens["privacy_path"] = legal.privacy_path
    tokens["terms_path"] = legal.terms_path

    for key, value in pairs(legal.operator) do
        tokens["operator." .. key] = value
    end

    for key, value in pairs(legal.third_parties) do
        tokens["third_parties." .. key] = value
    end

    for key, value in pairs(legal.infrastructure) do
        tokens["infrastructure." .. key] = value
    end

    tokens["refund.provider"] = legal.refund.provider

    tokens["retention.log_retention_days"] = tostring(retention.log_retention_days)
    tokens["retention.backup_retention_days"] = tostring(retention.backup_retention_days)
    tokens["retention.inactive_account_days"] = tostring(retention.inactive_account_days)
    tokens["retention.chat_message_retention_days"] = tostring(retention.chat_message_retention_days)
    tokens["retention.email_code_ttl_min"] = tostring(math.floor(retention.email_code_ttl_sec / 60))
    tokens["retention.captcha_token_ttl_min"] = tostring(math.floor(retention.captcha_token_ttl_sec / 60))
end

local validate = function ()
    local problems = {}

    for _, check in ipairs(CHECKS) do
        local value = legal.operator[(check.key:gsub("^operator%.", ""))]

        if type(value) == "string" and value ~= "" then
            local ok

            if check.pattern then
                ok = value:match(check.pattern) ~= nil
            else
                ok = #value >= check.min
            end

            if not ok then
                problems[#problems + 1] = string.format("%s (%s): %s, получено «%s»",
                    check.key, LABELS[check.key] or check.key, check.hint, value)
            end
        end
    end

    return problems
end

local escape = function (value)
    value = value:gsub("&", "&amp;")
    value = value:gsub("<", "&lt;")
    value = value:gsub(">", "&gt;")
    value = value:gsub('"', "&quot;")
    return value
end

local read_file = function (path)
    local file, err = io.open(path, "rb")
    if not file then
        return nil, err
    end

    local content = file:read("*a")
    file:close()

    return content
end

local write_file = function (path, content)
    local file, err = io.open(path, "wb")
    if not file then
        return nil, err
    end

    file:write(content)
    file:close()

    return true
end

local substitute = function (text)
    local missing = {}
    local placeholders = {}
    local seen = {}

    local result = text:gsub("{{([%w_%.]+)}}", function (key)
        local value = tokens[key]

        if value == nil then
            missing[#missing + 1] = key
            return "{{" .. key .. "}}"
        end

        if value == "" then
            if not seen[key] then
                seen[key] = true
                placeholders[#placeholders + 1] = key
            end
            return escape("[" .. (LABELS[key] or key) .. ": не заполнено]")
        end

        return escape(value)
    end)

    return result, missing, placeholders
end

local close_list = function (out, state)
    if state.list then
        state.count = state.count + 1
        out[state.count] = "</ul>"
        state.list = false
    end
end

local add = function (out, state, tag, text)
    close_list(out, state)
    state.count = state.count + 1
    out[state.count] = string.format("<%s>%s</%s>", tag, text, tag)
end

local add_item = function (out, state, text)
    if not state.list then
        state.count = state.count + 1
        out[state.count] = "<ul>"
        state.list = true
    end

    state.count = state.count + 1
    out[state.count] = "<li>" .. text .. "</li>"
end

local add_heading = function (out, state, number, heading)
    close_list(out, state)
    state.count = state.count + 1
    out[state.count] = string.format('<h2 id="s%s">%s</h2>', number, escape(number .. ". " .. heading))
end

local to_html = function (text)
    local out = {}
    local state = {count = 0, list = false}
    local meta = {}
    local skipped_title = false

    for raw in (text .. "\n"):gmatch("(.-)\r?\n") do
        local line = raw:gsub("%s+$", "")
        local trimmed = line:gsub("^%s+", "")

        if trimmed == "" then
            close_list(out, state)
        elseif not skipped_title then
            skipped_title = true
        elseif trimmed:match("^Версия:") or trimmed:match("^Дата вступления") or trimmed:match("^Последнее обновление") then
            meta[#meta + 1] = trimmed
        else
            local number, heading = trimmed:match("^(%d+)%.%s+(.+)$")

            if number and not heading:match("^%d") then
                add_heading(out, state, number, heading)
            else
                local lead, marker = line:match("^(%s+)(.-)%)%s")

                if lead and marker and #marker <= 3 then
                    add_item(out, state, escape(trimmed))
                else
                    add(out, state, "p", escape(trimmed))
                end
            end
        end
    end

    close_list(out, state)

    return table.concat(out, "\n"), table.concat(meta, " · ")
end

local page = function (config, body, meta)
    local meta_line = ""

    if meta ~= "" then
        meta_line = string.format('\n            <p class="legal-meta">%s</p>', meta)
    end

    return string.format([[<!DOCTYPE html>
<html lang="ru">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>%s</title>
    <meta name="description" content="%s">
    <meta name="robots" content="index, follow">
    <link rel="canonical" href="%s">
    <link rel="icon" type="image/x-icon" href="res/images/favicon.ico">
    <link rel="stylesheet" href="css/fonts.css">
    <link rel="stylesheet" href="css/pages/legal.css">
</head>
<body>
    <main class="legal-page">
        <nav class="legal-nav">
            <a href="/">sWorld</a>
            <a href="%s">Политика конфиденциальности</a>
            <a href="%s">Условия использования</a>
        </nav>
        <article>
            <h1>%s</h1>%s
%s
        </article>
    </main>
    <footer class="legal-footer">
        <a href="/developers.html" class="copyright">© 2026 sWorld</a>
        <div class="footer-links">
            <a href="%s">Политика конфиденциальности</a>
            <a href="%s">Условия использования</a>
        </div>
    </footer>
</body>
</html>]], escape(config.title), escape(config.description), config.canonical,
            legal.privacy_path, legal.terms_path, escape(config.title), meta_line, body,
            legal.privacy_path, legal.terms_path)
end

local render = function (config)
    local text, read_err = read_file(config.source)
    if not text then
        return nil, string.format("не удалось прочитать %s: %s", config.source, tostring(read_err)), {}, {}
    end

    local substituted, missing, placeholders = substitute(text)
    local body, meta = to_html(substituted)

    return page(config, body, meta), nil, missing, placeholders
end

local main = function (args)
    local failed = 0

    fill()

    local problems = validate()

    if #problems > 0 then
        for _, problem in ipairs(problems) do
            io.stderr:write(string.format("ОШИБКА: некорректные реквизиты в config/legal.lua: %s\n", problem))
        end

        io.stderr:write("Документы не собраны, исправьте config/legal.lua\n")
        os.exit(1)
    end

    local check = false
    for _, arg in ipairs(args) do
        if arg == "--check" then
            check = true
        end
    end

    for _, config in ipairs(SOURCES) do
        local html, render_err, missing, placeholders = render(config)

        if not html then
            io.stderr:write(string.format("ОШИБКА: %s\n", tostring(render_err)))
            failed = failed + 1
        else
            if #missing > 0 then
                io.stderr:write(string.format("ОШИБКА: в %s не найдены токены: %s\n",
                    config.source, table.concat(missing, ", ")))
                failed = failed + 1
            end

            if #placeholders > 0 then
                io.stderr:write(string.format("ВНИМАНИЕ: в %s не заполнены реквизиты: %s\n",
                    config.output, table.concat(placeholders, ", ")))
            end

            if check then
                local current = read_file(config.output)

                if current ~= html then
                    io.stderr:write(string.format("ОШИБКА: %s устарел, запустите luajit tools/legal/render.lua\n",
                        config.output))
                    failed = failed + 1
                else
                    io.stdout:write(string.format("OK: %s соответствует %s\n", config.output, config.source))
                end
            else
                local ok, write_err = write_file(config.output, html)

                if not ok then
                    io.stderr:write(string.format("ОШИБКА: не удалось записать %s: %s\n",
                        config.output, tostring(write_err)))
                    failed = failed + 1
                else
                    io.stdout:write(string.format("Собрано: %s -> %s\n", config.source, config.output))
                end
            end
        end
    end

    if failed > 0 then
        os.exit(1)
    end
end

main(arg)