-- main/services/user/age_check.lua
local logs = require("luhtp.logs")
local legal = require("config.legal")

local age_check = function (birth_date, ip)
    local host = tostring(ip)

    if type(birth_date) ~= "string" or birth_date == "" then
        logs:write("warning",
            string.format("[main/services/user/age_check.lua] Не передана дата рождения. ip: %s", host))
        return nil, "user.birth_date_required"
    end

    if #birth_date ~= 10 then
        logs:write("warning",
            string.format("[main/services/user/age_check.lua] Некорректная длина даты рождения. дата: %s, ip: %s",
                birth_date, host))
        return nil, "user.birth_date_invalid"
    end

    local year, month, day = birth_date:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    year = tonumber(year)
    month = tonumber(month)
    day = tonumber(day)

    if not year or not month or not day or month < 1 or month > 12 or day < 1 or day > 31 then
        logs:write("warning",
            string.format("[main/services/user/age_check.lua] Некорректный формат даты рождения. дата: %s, ip: %s",
                birth_date, host))
        return nil, "user.birth_date_invalid"
    end

    local now = os.date("*t")

    if year < 1900 or year > now.year then
        logs:write("warning",
            string.format("[main/services/user/age_check.lua] Некорректный год рождения. дата: %s, ip: %s",
                birth_date, host))
        return nil, "user.birth_date_invalid"
    end

    local age = now.year - year

    if now.month < month or (now.month == month and now.day < day) then
        age = age - 1
    end

    if age < 0 or age > 120 then
        logs:write("warning",
            string.format("[main/services/user/age_check.lua] Некорректный возраст. дата: %s, возраст: %d, ip: %s",
                birth_date, age, host))
        return nil, "user.birth_date_invalid"
    end

    if age < legal.age_min then
        logs:write("info",
            string.format("[main/services/user/age_check.lua] Проверка возраста: отказ. дата: %s, возраст: %d, минимум: %d, время: %s, ip: %s",
                birth_date, age, legal.age_min, os.date("!%Y-%m-%dT%H:%M:%SZ"), host))
        return nil, "user.age_too_young"
    end

    logs:write("info",
        string.format("[main/services/user/age_check.lua] Проверка возраста: пройдена. возраст: %d, минимум: %d, время: %s, ip: %s",
            age, legal.age_min, os.date("!%Y-%m-%dT%H:%M:%SZ"), host))

    return true
end

return age_check