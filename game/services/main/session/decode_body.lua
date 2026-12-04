-- game/services/main/session/decode_body.lua
local cjson = require("cjson")
local logs = require("luhtp.logs")

local decode_body = function (body)
    if type(body) ~= "string" or body == "" then
        return nil, "main.empty_response"
    end

    local ok, data = pcall(cjson.decode, body)

    if not ok then
        logs:write("error", string.format(
            "[services/main/session/decode_body.lua] Ошибка декодирования ответа main сервера. error: %s",
                tostring(data)))
        return nil, "main.invalid_response"
    end

    if type(data) ~= "table" then
        logs:write("error", string.format(
            "[services/main/session/decode_body.lua] Ответ main сервера не является объектом. тип: %s",
                type(data)))
        return nil, "main.invalid_response"
    end

    return data
end

return decode_body