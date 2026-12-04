-- game/services/user/admin/scripts/remove.lua
local logs = require("luhtp.logs")
local fs = require("lunet.fs")
local is_id = require("services.user.admin.scripts.is_id")
local path_of = require("services.user.admin.scripts.path_of")

local remove_script = function (id)
    if not is_id(id) then
        logs:write("warning", string.format(
            "[services/user/admin/scripts/remove.lua] Некорректный id скрипта. id: %s, тип: %s",
                tostring(id), type(id)))
        return nil, "admin.id_invalid"
    end

    local path = path_of(id)
    local stat = fs.stat(path)

    if not stat then
        return nil, "admin.script_not_found"
    end

    local ok, err = os.remove(path)
    if not ok then
        logs:write("error", string.format(
            "[services/user/admin/scripts/remove.lua] Не удалось удалить скрипт. id: %s, ошибка: %s",
                id, tostring(err)))
        return nil, "admin.script_delete_failed"
    end

    logs:write("info",
        string.format("[services/user/admin/scripts/remove.lua] Скрипт удалён. id: %s",
            id))

    return true
end

return remove_script