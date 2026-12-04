-- game/services/user/admin/scripts/list.lua
local logs = require("luhtp.logs")
local fs = require("lunet.fs")
local constants = require("services.user.admin.scripts.constants")
local read_json = require("services.user.admin.scripts.read_json")
local compare_updated = require("services.user.admin.scripts.compare_updated")
local entry_name = require("services.user.admin.scripts.entry_name")

local scripts_list = function (kind)
    local entries, err = fs.scandir(constants.DIRECTORY)
    if not entries then
        logs:write("error", string.format(
            "[services/user/admin/scripts/list.lua] Не удалось прочитать папку скриптов. папка: %s, ошибка: %s",
                constants.DIRECTORY, tostring(err)))
        return {}, nil
    end

    local items = {}
    local count = 0

    local add_item = function (name)
        if type(name) ~= "string" or #name <= 5 or name:sub(-5) ~= constants.SUFFIX then
            return
        end

        local record = read_json(constants.DIRECTORY .. "/" .. name)
        if record and record.kind == kind and type(record.id) == "string" then
            count = count + 1
            items[count] = {
                id = record.id,
                name = type(record.name) == "string" and record.name or "",
                description = type(record.description) == "string" and record.description or "",
                type = record.type,
                params = record.params,
                updated = record.updated
            }
        end
    end

    for i = 1, #entries do
        add_item(entry_name(entries[i]))
    end

    if #entries == 0 and next(entries) ~= nil then
        for key, entry in pairs(entries) do
            add_item(entry_name(entry) or key)
        end
    end

    table.sort(items, compare_updated)

    return items
end

return scripts_list