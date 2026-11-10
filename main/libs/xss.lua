-- main/libs/xss.lua
local ENTITY_MAP = {
    ['<'] = '&lt;',
    ['>'] = '&gt;',
    ['"'] = '&quot;',
    ["'"] = '&#x27;',
    ['/'] = '&#x2F;',
    ['&'] = '&amp;',
    ['='] = '&#x3D;',
    ['`'] = '&#x60;',
    ['('] = '&#40;',
    [')'] = '&#41;',
    ['{'] = '&#123;',
    ['}'] = '&#125;',
    ['['] = '&#91;',
    [']'] = '&#93;',
    [';'] = '&#59;',
    ['+'] = '&#43;'
}

local DANGEROUS_PATTERNS = {
    "javascript:",
    "vbscript:",
    "data:",
    "onload=",
    "onerror=",
    "onclick=",
    "onmouseover=",
    "onfocus=",
    "onblur=",
    "expression%(",
    "eval%(",
    "alert%(",
    "document%.cookie",
    "window%.location",
    "document%.write",
    "innerHTML",
    "outerHTML",
    "insertAdjacentHTML",
    "setTimeout",
    "setInterval",
    "Function%(",
    "onpointerenter=",
    "onkeydown=",
    "oninput=",
    "fetch%(",
    "XMLHttpRequest",
    "import%(",
    "script",
    "iframe",
    "meta%s+http%-equiv",
    "basehref",
    "formaction=",
    "xlink:href",
    "style[^>]*expression",
    "url%(",
    "@import",
    "behavior:"
}

local function is_ascii_control(char_byte)
    return char_byte < 32 or char_byte == 127
end

local function validate_utf8(text)
    if type(text) ~= "string" then
        return false
    end

    local i = 1
    local len = #text

    while i <= len do
        local byte = text:byte(i)

        if byte < 128 then
            i = i + 1
        elseif byte >= 194 and byte <= 223 then
            if i + 1 > len then return false end
            local next_byte = text:byte(i + 1)
            if next_byte < 128 or next_byte > 191 then return false end
            i = i + 2
        elseif byte >= 224 and byte <= 239 then
            if i + 2 > len then return false end
            local next_byte1, next_byte2 = text:byte(i + 1), text:byte(i + 2)
            if next_byte1 < 128 or next_byte1 > 191 or next_byte2 < 128 or next_byte2 > 191 then
                return false
            end
            i = i + 3
        elseif byte >= 240 and byte <= 244 then
            if i + 3 > len then return false end
            local next_byte1, next_byte2, next_byte3 = text:byte(i + 1), text:byte(i + 2), text:byte(i + 3)
            if next_byte1 < 128 or next_byte1 > 191 or next_byte2 < 128 or next_byte2 > 191 or next_byte3 < 128 or next_byte3 > 191 then
                return false
            end
            i = i + 4
        else
            return false
        end
    end

    return true
end

local function html_escape(text)
    if type(text) ~= "string" then
        return tostring(text)
    end

    if not validate_utf8(text) then
        return "[Invalid UTF-8]"
    end

    local result = {}
    local len = #text

    for i = 1, len do
        local char = text:sub(i, i)
        local replacement = ENTITY_MAP[char]

        if replacement then
            result[#result + 1] = replacement
        elseif is_ascii_control(char:byte()) then
            result[#result + 1] = ""
        else
            result[#result + 1] = char
        end
    end

    return table.concat(result)
end

local function is_safe_content(content)
    if type(content) ~= "string" then
        return false
    end

    if not validate_utf8(content) then
        return false
    end

    local lower_content = content:lower()
    for _, pattern in ipairs(DANGEROUS_PATTERNS) do
        if lower_content:find(pattern) then
            return false
        end
    end

    local temp_content = content:gsub("<!%-%-.-%-%->", ""):gsub("%[CDATA%[.-%]%]", "")

    local open_tags = {}
    local last_tag_pos = 1

    while true do
        local tag_start, tag_end, tag, closing = temp_content:find("<(%/?)([%w]+)[^>]*>", last_tag_pos)
        if not tag_start then break end

        if closing == "" then
            open_tags[#open_tags + 1] = tag:lower()
        else
            local last_open = open_tags[#open_tags]
            if last_open == tag:lower() then
                table.remove(open_tags)
            else
                return false
            end
        end

        last_tag_pos = tag_end + 1
    end

    return #open_tags == 0
end

local function safe_html(template, data)
    if type(template) ~= "string" then
        return ""
    end

    data = data or {}

    return template:gsub("{{([^{}]+)}}", function(key)
        local value = data[key:match("^%s*(.-)%s*$")] or ""
        return html_escape(value)
    end)
end

local exports = {}

exports.escape = html_escape
exports.html_escape = html_escape
exports.safe_html = safe_html
exports.is_safe_content = is_safe_content
exports.validate_utf8 = validate_utf8

return exports