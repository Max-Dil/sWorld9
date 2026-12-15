-- game/services/chat/command/target.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local target = function (token)
    if type(token) ~= "string" or token == "" then
        logs:write("warning", string.format(
            "[services/chat/command/target.lua] Некорректный адресат команды. token: %s",
                tostring(token)))
        return nil, "chat.command_usage"
    end

    local stmt, err

    if token:match("^%d+$") then
        stmt, err = sqlite:prepare([[
            SELECT id, username, is_admin
            FROM users
            WHERE id = ?
        ]])
    else
        stmt, err = sqlite:prepare([[
            SELECT id, username, is_admin
            FROM users
            WHERE username = ?
        ]])
    end

    if not stmt then
        logs:write("error", string.format(
            "[services/chat/command/target.lua] Не удалось подготовить запрос. token: %s, ошибка: %s",
                token, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    if token:match("^%d+$") then
        stmt:bind_values(tonumber(token))
    else
        stmt:bind_values(token)
    end

    local res = stmt:step()

    if res == sqlite.DONE then
        logs:write("warning", string.format(
            "[services/chat/command/target.lua] Игрок не найден. token: %s",
                token))
        return nil, "chat.command_user_not_found"
    elseif res ~= sqlite.ROW then
        logs:write("error", string.format(
            "[services/chat/command/target.lua] Ошибка поиска игрока. token: %s, код: %s, ошибка: %s",
                token, tostring(res), tostring(sqlite:errmsg())))
        return nil, "common.execute_failed"
    end

    local user_id = stmt:get_value(0)
    local username = stmt:get_value(1)
    local is_admin = stmt:get_value(2)

    return {
        id = user_id,
        username = type(username) == "string" and username or tostring(user_id),
        is_admin = is_admin == 1
    }
end

return target
