-- game/services/bots/context/encode.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")

local encode = function (context)
    if type(context) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/context/encode.lua] Контекст должен быть таблицей. Тип: %s",
                type(context)))
        return nil, "bots.context_invalid"
    end

    local ok, encoded = pcall(cjson.encode, context)

    if ok and type(encoded) == "string" then
        return encoded
    end

    for key, value in pairs(context) do
        local ok_section, err = pcall(cjson.encode, value)

        if not ok_section then
            logs:write("error",
                string.format("[services/bots/context/encode.lua] Секция контекста не кодируется. Секция: %s, Ошибка: %s",
                    tostring(key), tostring(err)))
            context[key] = nil
        end
    end

    ok, encoded = pcall(cjson.encode, context)

    if not ok or type(encoded) ~= "string" then
        logs:write("error",
            string.format("[services/bots/context/encode.lua] Не удалось закодировать контекст бота. Ошибка: %s",
                tostring(encoded)))
        return nil, "bots.context_encode_failed"
    end

    return encoded
end

return encode