-- game/services/user/admin/scripts/get.lua
local logs = require("luhtp.logs")
local is_id = require("services.user.admin.scripts.is_id")
local path_of = require("services.user.admin.scripts.path_of")
local read_json = require("services.user.admin.scripts.read_json")

local get = function (id)
    if not is_id(id) then
        logs:write("warning", string.format(
            "[services/user/admin/scripts/get.lua] Некорректный id скрипта. id: %s, тип: %s",
                tostring(id), type(id)))
        return nil, "admin.id_invalid"
    end

    local record, err = read_json(path_of(id))
    if not record then
        logs:write("warning", string.format(
            "[services/user/admin/scripts/get.lua] Не удалось прочитать скрипт. id: %s, ошибка: %s",
                id, tostring(err)))
        return nil, "admin.script_not_found"
    end

    return record
end

return get