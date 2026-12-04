-- game/services/quests/special.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local unlock_builds = function (user_id)
    local stmt, err = sqlite:prepare(
        "SELECT x, y FROM cells WHERE user_id = ? AND build_timer IS NOT NULL")

    if not stmt then
        logs:write("error", string.format(
            "[services/quests/special.lua] Не удалось подготовить запрос стройки. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil
    end

    stmt:bind_values(user_id)

    local cells = {}

    for row in stmt:nrows() do
        cells[#cells + 1] = row
    end

    if #cells == 0 then
        return cells
    end

    local res, exec_err = sqlite:execute(
        "UPDATE cells SET build_timer = NULL WHERE user_id = ? AND build_timer IS NOT NULL", user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/quests/special.lua] Не удалось снять таймеры стройки. user_id: %d, ошибка: %s",
                user_id, tostring(exec_err or sqlite:errmsg())))
        return nil
    end

    return cells
end

local unlock_units = function (user_id)
    local stmt, err = sqlite:prepare(
        "SELECT x, y FROM cells WHERE user_id = ? AND unit_timer IS NOT NULL")

    if not stmt then
        logs:write("error", string.format(
            "[services/quests/special.lua] Не удалось подготовить запрос отрядов. user_id: %d, ошибка: %s",
                user_id, tostring(err or sqlite:errmsg())))
        return nil
    end

    stmt:bind_values(user_id)

    local cells = {}

    for row in stmt:nrows() do
        cells[#cells + 1] = row
    end

    if #cells == 0 then
        return cells
    end

    local res, exec_err = sqlite:execute(
        "UPDATE cells SET unit_timer = NULL WHERE user_id = ? AND unit_timer IS NOT NULL", user_id)

    if res ~= sqlite.DONE then
        logs:write("error", string.format(
            "[services/quests/special.lua] Не удалось снять таймеры отрядов. user_id: %d, ошибка: %s",
                user_id, tostring(exec_err or sqlite:errmsg())))
        return nil
    end

    return cells
end

local apply = function (user_id, special)
    if special == "unlock_builds" then
        local cells = unlock_builds(user_id)

        if cells then
            logs:write("info", string.format(
                "[services/quests/special.lua] Сняты таймеры стройки. user_id: %d, клеток: %d",
                    user_id, #cells))
        end

        return cells
    end

    if special == "unlock_units" then
        local cells = unlock_units(user_id)

        if cells then
            logs:write("info", string.format(
                "[services/quests/special.lua] Сняты таймеры отрядов. user_id: %d, клеток: %d",
                    user_id, #cells))
        end

        return cells
    end

    if special ~= nil then
        logs:write("warning", string.format(
            "[services/quests/special.lua] Неизвестный особый эффект квеста. user_id: %d, special: %s",
                user_id, tostring(special)))
    end

    return nil
end

return apply