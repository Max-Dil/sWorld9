-- game/services/user/set_key.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

local set_key = function (user_id, set_clause, value, count)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/user/set_key.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    if type(set_clause) ~= "string" or set_clause == "" then
        logs:write("warning", string.format(
            "[services/user/set_key.lua] set_clause не является строкой или пустой. set_clause: %s, тип: %s",
                tostring(set_clause), type(set_clause)))
        return nil, "user.set_clause_invalid"
    end

    local sql = "UPDATE users SET " .. set_clause .. " WHERE id = ?"
    local res, err

    if type(value) == "table" then
        local n = count or #value
        value[n + 1] = user_id
        res, err = sqlite:execute(sql, table.unpack(value, 1, n + 1))
    elseif value == nil then
        res, err = sqlite:execute(sql, user_id)
    else
        res, err = sqlite:execute(sql, value, user_id)
    end

    if not res then
        logs:write("error", string.format(
            "[services/user/set_key.lua] Не удалось подготовить запрос. user_id: %d, set_clause: %s, sql: %s, ошибка: %s",
                user_id, set_clause, sql, tostring(err)))
        return nil, "common.prepare_failed"
    end

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/user/set_key.lua] Не удалось обновить данные. user_id: %d, set_clause: %s, код: %s, ошибка: %s",
                user_id, set_clause, tostring(res), sqlite:errmsg()))
        return nil, "user.update_failed"
    end

    return true
end

return set_key