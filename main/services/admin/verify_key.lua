-- main/services/admin/verify_key.lua
local bit = require("bit")

local logs = require("luhtp.logs")
local config = require("libs.config")

local MAX_KEY_LENGTH = 256

local conf_admin_key = config.get("ADMIN_KEY")

if not conf_admin_key or conf_admin_key == "" then
    logs:write("error",
        "[services/admin/verify_key.lua] Не задан ADMIN_KEY в .env, вход администраторов заблокирован")
end

local safe_equal = function (a, b)
    if type(a) ~= "string" or type(b) ~= "string" then
        return false
    end

    if #a ~= #b then
        return false
    end

    local diff = 0
    for i = 1, #a do
        diff = bit.bor(diff, bit.bxor(a:byte(i), b:byte(i)))
    end

    return diff == 0
end

local verify_key = function (key)
    if not conf_admin_key or conf_admin_key == "" then
        logs:write("error",
            "[services/admin/verify_key.lua] ADMIN_KEY не задан в .env, проверка ключа невозможна")
        return false, "admin.key_not_configured"
    end

    if type(key) ~= "string" then
        logs:write("warning", string.format(
            "[services/admin/verify_key.lua] Ключ админки не передан. тип: %s", type(key)))
        return false, nil
    end

    if key == "" then
        logs:write("warning", "[services/admin/verify_key.lua] Передан пустой ключ админки")
        return false, nil
    end

    if #key > MAX_KEY_LENGTH then
        logs:write("warning", string.format(
            "[services/admin/verify_key.lua] Ключ админки слишком длинный. size: %d", #key))
        return false, nil
    end

    if not safe_equal(key, conf_admin_key) then
        logs:write("warning", "[services/admin/verify_key.lua] Неверный ключ админки")
        return false, nil
    end

    logs:write("info", "[services/admin/verify_key.lua] Ключ админки верный")
    return true, nil
end

return verify_key