-- game/services/user/admin/scripts/save.lua
local logs = require("luhtp.logs")
local is_id = require("services.user.admin.scripts.is_id")
local path_of = require("services.user.admin.scripts.path_of")
local read_json = require("services.user.admin.scripts.read_json")
local write_json = require("services.user.admin.scripts.write_json")

local save = function (record)
    local id = record.id

    if not is_id(id) then
        logs:write("warning", string.format(
            "[services/user/admin/scripts/save.lua] Некорректный id скрипта. id: %s, тип: %s",
                tostring(id), type(id)))
        return nil, "admin.id_invalid"
    end

    record.updated = os.time()

    if not record.created then
        local existing = read_json(path_of(id))
        record.created = existing and existing.created or record.updated
    end

    local ok, err = write_json(path_of(id), record)
    if not ok then
        logs:write("error", string.format(
            "[services/user/admin/scripts/save.lua] Не удалось сохранить скрипт. id: %s, ошибка: %s",
                id, tostring(err)))
        return nil, "admin.script_save_failed"
    end

    logs:write("info", string.format(
        "[services/user/admin/scripts/save.lua] Скрипт сохранён. id: %s, тип: %s, вид: %s",
            id, tostring(record.type), tostring(record.kind)))

    return record
end

return save