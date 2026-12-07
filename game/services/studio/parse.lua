-- game/services/studio/parse.lua
local logs = require("luhtp.logs")
local constants = require("services.studio.constants")
local parse_value = require("services.studio.parse_value")

local ALIASES = {
    create_cell = "cell_create",
    create_unit = "unit_create",
    move = "unit_move",
    attack = "unit_attack"
}

local split_line = function (text, tokens)
    local length = #text
    local index = 1

    while index <= length do
        local byte = string.byte(text, index)

        if byte == 32 or byte == 9 then
            index = index + 1
        else
            local start = index
            local in_quote = false

            while index <= length do
                local current = string.byte(text, index)

                if current == 34 then
                    in_quote = not in_quote
                elseif not in_quote and (current == 32 or current == 9) then
                    break
                end

                index = index + 1
            end

            tokens[#tokens + 1] = string.sub(text, start, index - 1)
        end
    end

    return tokens
end

local parse = function (code)
    if type(code) ~= "string" then
        logs:write("warning", string.format(
            "[services/studio/parse.lua] Код сценария не является строкой. тип: %s",
                type(code)))
        return nil, nil, { { line = 0, code = "studio.code_invalid", action = "" } }
    end

    if code == "" then
        return nil, nil, { { line = 0, code = "studio.code_empty", action = "" } }
    end

    if #code > constants.max_code_bytes then
        logs:write("warning", string.format(
            "[services/studio/parse.lua] Код сценария превышает лимит. размер: %d, лимит: %d",
                #code, constants.max_code_bytes))
        return nil, nil, { { line = 0, code = "studio.limit_exceeded", action = "" } }
    end

    local actions = {}
    local errors = {}
    local warnings = {}
    local tokens = {}
    local line_number = 0
    local steps = 0

    for raw_line in string.gmatch(code .. "\n", "([^\n]*)\n") do
        line_number = line_number + 1

        if line_number > constants.max_lines then
            errors[#errors + 1] = { line = line_number, code = "studio.limit_exceeded", action = "" }
            break
        end

        local trimmed = string.match(raw_line, "^%s*(.-)%s*$")

        if trimmed ~= "" and string.sub(trimmed, 1, 1) ~= "#" then
            table.clear(tokens)
            split_line(trimmed, tokens)

            local action_name = tokens[1]
            local mapped = ALIASES[action_name] or action_name
            local params = {}
            local line_ok = true

            for i = 2, #tokens do
                local token = tokens[i]
                local key, value = string.match(token, "^([^:]+):(.*)$")

                if not key or key == "" then
                    errors[#errors + 1] = { line = line_number, code = "studio.param_invalid", action = mapped }
                    line_ok = false
                else
                    local parsed, value_err = parse_value(value)

                    if parsed == nil and value_err then
                        errors[#errors + 1] = { line = line_number, code = "studio.param_invalid", action = mapped }
                        line_ok = false
                    else
                        params[key] = parsed
                    end
                end
            end

            if line_ok then
                steps = steps + 1

                if steps > constants.max_steps then
                    errors[#errors + 1] = { line = line_number, code = "studio.limit_exceeded", action = mapped }
                    break
                end

                actions[#actions + 1] = { line = line_number, action = mapped, params = params }
            end
        end
    end

    return actions, warnings, errors
end

return parse