-- game/services/user/admin/scripts.lua
local logs = require("luhtp.logs")
local fs = require("lunet.fs")
local cjson = require("cjson")

local SCRIPTS_DIR = "scripts"
local MAX_ID_LENGTH = 64

pcall(os.execute, "mkdir -p " .. SCRIPTS_DIR)

local is_id = function (id)
    return type(id) == "string"
        and #id > 0
        and #id <= MAX_ID_LENGTH
        and id:match("^[%w%-]+$") ~= nil
end

local path_of = function (id)
    return SCRIPTS_DIR .. "/" .. id .. ".json"
end

local read_json = function (path)
    local fd, err = fs.open(path, "r")
    if not fd then
        return nil, err
    end

    local stat = fs.stat(path)
    local size = stat and stat.size or 0

    local data
    if size > 0 then
        data = fs.read(fd, size)
    end

    fs.close(fd)

    if not data or data == "" then
        return nil, "file is empty"
    end

    local ok, record = pcall(cjson.decode, data)
    if not ok or type(record) ~= "table" then
        return nil, tostring(record)
    end

    return record
end

local write_json = function (path, record)
    local data = cjson.encode(record)

    local fd, err = fs.open(path, "w")
    if not fd then
        return nil, err
    end

    local written = fs.write(fd, data)
    fs.close(fd)

    if type(written) ~= "number" then
        return nil, tostring(written or "write failed")
    end

    return true
end

local extract_params = function (code)
    local seen = {}
    local names = {}
    local count = 0

    for name in string.gmatch(code, "params%.([%a_][%w_]*)") do
        if not seen[name] then
            seen[name] = true
            count = count + 1
            names[count] = name
        end
    end

    for name in string.gmatch(code, 'params%["([%a_][%w_]*)"%]') do
        if not seen[name] then
            seen[name] = true
            count = count + 1
            names[count] = name
        end
    end

    return names
end

local get = function (id)
    if not is_id(id) then
        logs:write("warning", string.format(
            "[services/user/admin/scripts.lua] Некорректный id скрипта. id: %s, тип: %s",
                tostring(id), type(id)))
        return nil, "admin.id_invalid"
    end

    local record, err = read_json(path_of(id))
    if not record then
        logs:write("warning", string.format(
            "[services/user/admin/scripts.lua] Не удалось прочитать скрипт. id: %s, ошибка: %s",
                id, tostring(err)))
        return nil, "admin.script_not_found"
    end

    return record
end

local save = function (record)
    local id = record.id

    if not is_id(id) then
        logs:write("warning", string.format(
            "[services/user/admin/scripts.lua] Некорректный id скрипта. id: %s, тип: %s",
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
            "[services/user/admin/scripts.lua] Не удалось сохранить скрипт. id: %s, ошибка: %s",
                id, tostring(err)))
        return nil, "admin.script_save_failed"
    end

    logs:write("info", string.format(
        "[services/user/admin/scripts.lua] Скрипт сохранён. id: %s, тип: %s, вид: %s",
            id, tostring(record.type), tostring(record.kind)))

    return record
end

local remove = function (id)
    if not is_id(id) then
        logs:write("warning", string.format(
            "[services/user/admin/scripts.lua] Некорректный id скрипта. id: %s, тип: %s",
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
            "[services/user/admin/scripts.lua] Не удалось удалить скрипт. id: %s, ошибка: %s",
                id, tostring(err)))
        return nil, "admin.script_delete_failed"
    end

    logs:write("info", string.format(
        "[services/user/admin/scripts.lua] Скрипт удалён. id: %s", id))

    return true
end

local compare_updated = function (a, b)
    local ua = a.updated or 0
    local ub = b.updated or 0
    if ua ~= ub then
        return ua > ub
    end
    return a.id < b.id
end

local entry_name = function (entry)
    if type(entry) == "string" then
        return entry
    end

    if type(entry) == "table" then
        if type(entry.name) == "string" then
            return entry.name
        end
        if type(entry.filename) == "string" then
            return entry.filename
        end
    end

    return nil
end

local list = function (kind)
    local entries, err = fs.scandir(SCRIPTS_DIR)
    if not entries then
        logs:write("error", string.format(
            "[services/user/admin/scripts.lua] Не удалось прочитать папку скриптов. папка: %s, ошибка: %s",
                SCRIPTS_DIR, tostring(err)))
        return {}, nil
    end

    local names = {}
    local n_names = 0

    for i = 1, #entries do
        n_names = n_names + 1
        names[n_names] = entries[i]
    end

    if n_names == 0 and next(entries) ~= nil then
        for key in pairs(entries) do
            n_names = n_names + 1
            names[n_names] = key
        end
    end

    local items = {}
    local count = 0

    for i = 1, n_names do
        local name = entry_name(names[i])

        if name and #name > 5 and name:sub(-5) == ".json" then
            local record = read_json(SCRIPTS_DIR .. "/" .. name)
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
    end

    table.sort(items, compare_updated)

    return items
end

local exports = {}

exports.is_id = is_id
exports.get = get
exports.save = save
exports.remove = remove
exports.list = list
exports.extract_params = extract_params

return exports