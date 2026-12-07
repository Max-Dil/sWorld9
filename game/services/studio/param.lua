-- game/services/studio/param.lua
local logs = require("luhtp.logs")

local param = function (params, key, kind, required, min, max)
    local value = params[key]

    if value == nil then
        if required then
            logs:write("warning", string.format(
                "[services/studio/param.lua] Не передан обязательный параметр. Параметр: %s, вид: %s",
                    key, kind))
            return nil, "studio.param_missing"
        end
        return nil, nil
    end

    if kind == "int" then
        if type(value) ~= "number" or value % 1 ~= 0 then
            logs:write("warning", string.format(
                "[services/studio/param.lua] Параметр должен быть целым числом. Параметр: %s, значение: %s, тип: %s",
                    key, tostring(value), type(value)))
            return nil, "studio.param_invalid"
        end
    elseif kind == "number" then
        if type(value) ~= "number" then
            logs:write("warning", string.format(
                "[services/studio/param.lua] Параметр должен быть числом. Параметр: %s, значение: %s, тип: %s",
                    key, tostring(value), type(value)))
            return nil, "studio.param_invalid"
        end
    elseif kind == "string" then
        if type(value) ~= "string" then
            logs:write("warning", string.format(
                "[services/studio/param.lua] Параметр должен быть строкой. Параметр: %s, значение: %s, тип: %s",
                    key, tostring(value), type(value)))
            return nil, "studio.param_invalid"
        end
    elseif kind == "bool" then
        if type(value) ~= "boolean" and value ~= 0 and value ~= 1 then
            logs:write("warning", string.format(
                "[services/studio/param.lua] Параметр должен быть флагом. Параметр: %s, значение: %s, тип: %s",
                    key, tostring(value), type(value)))
            return nil, "studio.param_invalid"
        end
        return value == true or value == 1, nil
    elseif kind == "color" then
        if type(value) ~= "string" or value:match("^#%x%x%x%x%x%x$") == nil then
            logs:write("warning", string.format(
                "[services/studio/param.lua] Параметр должен быть цветом вида #rrggbb. Параметр: %s, значение: %s",
                    key, tostring(value)))
            return nil, "studio.param_invalid"
        end
        return value, nil
    else
        logs:write("error", string.format(
            "[services/studio/param.lua] Неизвестный вид проверки параметра. Параметр: %s, вид: %s",
                key, tostring(kind)))
        return nil, "studio.param_invalid"
    end

    if min ~= nil and value < min then
        logs:write("warning", string.format(
            "[services/studio/param.lua] Значение параметра меньше допустимого. Параметр: %s, значение: %s, минимум: %s",
                key, tostring(value), tostring(min)))
        return nil, "studio.param_invalid"
    end

    if max ~= nil and value > max then
        logs:write("warning", string.format(
            "[services/studio/param.lua] Значение параметра больше допустимого. Параметр: %s, значение: %s, максимум: %s",
                key, tostring(value), tostring(max)))
        return nil, "studio.param_invalid"
    end

    return value, nil
end

return param