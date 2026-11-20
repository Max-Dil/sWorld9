-- game/services/user/admin/login_codes.lua
local logs = require("luhtp.logs")
local config = require("libs.config")
local uuid = require("libs.uuid")

local CODE_PREFIX = "A"
local CODE_LENGTH = 37
local DEFAULT_TTL = 60

local codes = {}

local get_ttl = function ()
    local ttl = config.get_number("ADMIN_LOGIN_CODE_TTL")

    if not ttl or ttl < 1 then
        return DEFAULT_TTL
    end

    return ttl
end

local is_code = function (code)
    return type(code) == "string"
        and #code == CODE_LENGTH
        and code:sub(1, 1) == CODE_PREFIX
        and code:match("^A[%w%-]+$") ~= nil
end

local purge = function (now)
    for code, record in pairs(codes) do
        if record.expires <= now then
            codes[code] = nil
        end
    end
end

local issue = function (admin_id, user_id, username, incognito)
    if type(admin_id) ~= "number" or admin_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/user/admin/login_codes.lua] Не валидный id администратора. admin_id: %s, тип: %s",
                tostring(admin_id), type(admin_id)))
        return nil, "admin.access_denied"
    end

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/user/admin/login_codes.lua] Не валидный user_id. admin_id: %d, user_id: %s, тип: %s",
                admin_id, tostring(user_id), type(user_id)))
        return nil, "user.id_invalid"
    end

    local ttl = get_ttl()
    local now = os.time()

    purge(now)

    local code = CODE_PREFIX .. uuid()

    codes[code] = {
        admin_id = admin_id,
        user_id = user_id,
        username = type(username) == "string" and username ~= "" and username or nil,
        incognito = incognito ~= false,
        expires = now + ttl
    }

    logs:write("info", string.format(
        "[services/user/admin/login_codes.lua] Создан код входа на аккаунт. admin_id: %d, user_id: %d, ttl: %d, инкогнито: %s",
            admin_id, user_id, ttl, tostring(incognito ~= false)))

    return code
end

local consume = function (code, admin_id)
    if not is_code(code) then
        return nil, "admin.login_code_invalid"
    end

    local record = codes[code]

    if not record or record.expires <= os.time() then
        codes[code] = nil
        logs:write("warning",
            "[services/user/admin/login_codes.lua] Код входа не найден или истёк.")
        return nil, "admin.login_code_invalid"
    end

    if record.admin_id ~= admin_id then
        logs:write("warning", string.format(
            "[services/user/admin/login_codes.lua] Код входа выдан другому администратору. admin_id: %d, владелец кода: %d, user_id: %d",
                admin_id, record.admin_id, record.user_id))
        return nil, "admin.access_denied"
    end

    codes[code] = nil

    return record
end

local exports = {}

exports.is_code = is_code
exports.issue = issue
exports.consume = consume

return exports