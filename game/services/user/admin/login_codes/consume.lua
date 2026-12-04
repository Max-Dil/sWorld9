-- game/services/user/admin/login_codes/consume.lua
local logs = require("luhtp.logs")
local state = require("services.user.admin.login_codes.state")
local is_code = require("services.user.admin.login_codes.is_code")

local consume = function (code, admin_id)
    if not is_code(code) then
        return nil, "admin.login_code_invalid"
    end

    local record = state.codes[code]

    if not record or record.expires <= os.time() then
        state.codes[code] = nil
        logs:write("warning",
            string.format("[services/user/admin/login_codes/consume.lua] Код входа не найден или истёк."))
        return nil, "admin.login_code_invalid"
    end

    if record.admin_id ~= admin_id then
        logs:write("warning", string.format(
            "[services/user/admin/login_codes/consume.lua] Код входа выдан другому администратору. admin_id: %d, владелец кода: %d, user_id: %d",
                admin_id, record.admin_id, record.user_id))
        return nil, "admin.access_denied"
    end

    state.codes[code] = nil

    return record
end

return consume