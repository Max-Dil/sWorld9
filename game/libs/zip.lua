-- game/libs/zip.lua
local bit = require("bit")
local logs = require("luhtp.logs")

local band = bit.band
local bor = bit.bor
local bxor = bit.bxor
local rshift = bit.rshift
local lshift = bit.lshift
local char = string.char
local byte = string.byte
local format = string.format
local t_concat = table.concat
local os_date = os.date
local os_remove = os.remove
local io_open = io.open
local type = type

local LOCAL_SIGNATURE = char(80, 75, 3, 4)
local CENTRAL_SIGNATURE = char(80, 75, 1, 2)
local END_SIGNATURE = char(80, 75, 5, 6)

local crc_table = {}

for i = 0, 255 do
    local value = i

    for _ = 1, 8 do
        if band(value, 1) == 1 then
            value = bxor(0xEDB88320, rshift(value, 1))
        else
            value = rshift(value, 1)
        end
    end

    crc_table[i] = value
end

local crc32 = function (data)
    local crc = 0xFFFFFFFF
    local size = #data

    for i = 1, size do
        crc = bxor(crc_table[band(bxor(crc, byte(data, i)), 0xFF)], rshift(crc, 8))
    end

    return bxor(crc, 0xFFFFFFFF)
end

local u16 = function (value)
    return char(band(value, 0xFF), band(rshift(value, 8), 0xFF))
end

local u32 = function (value)
    if value < 0 then
        value = value + 4294967296
    end

    return char(band(value, 0xFF), band(rshift(value, 8), 0xFF), band(rshift(value, 16), 0xFF), band(rshift(value, 24), 0xFF))
end

local create = function (archive_path, entries)
    if type(archive_path) ~= "string" or archive_path == "" then
        logs:write("warning", "[libs/zip.lua] Не валидный путь архива")
        return nil, "common.path_invalid"
    end

    if type(entries) ~= "table" or #entries < 1 then
        logs:write("warning", "[libs/zip.lua] Пустой список файлов архива")
        return nil, "backup.entries_empty"
    end

    local file, open_err = io_open(archive_path, "wb")

    if not file then
        logs:write("error",
            format("[libs/zip.lua] Не удалось открыть архив на запись. путь: %s, ошибка: %s",
                tostring(archive_path), tostring(open_err)))
        return nil, "backup.archive_open_failed"
    end

    local now = os.time()
    local parts = os_date("*t", now)
    local dos_time = bor(lshift(parts.hour, 11), lshift(parts.min, 5), math.floor(parts.sec / 2))
    local dos_date = bor(lshift(parts.year - 1980, 9), lshift(parts.month, 5), parts.day)

    local central = {}
    local offset = 0
    local count = 0

    for i = 1, #entries do
        local entry = entries[i]
        local name = entry.name
        local data = entry.data

        if type(name) ~= "string" or name == "" then
            file:close()
            os_remove(archive_path)
            logs:write("warning",
                format("[libs/zip.lua] Не валидное имя файла в архиве. индекс: %d", i))
            return nil, "backup.entry_name_invalid"
        end

        if data == nil then
            local source = io_open(entry.path, "rb")

            if not source then
                file:close()
                os_remove(archive_path)
                logs:write("error",
                    format("[libs/zip.lua] Не удалось прочитать файл для архива. путь: %s",
                        tostring(entry.path)))
                return nil, "backup.entry_read_failed"
            end

            data = source:read("*a")
            source:close()
        end

        if type(data) ~= "string" then
            file:close()
            os_remove(archive_path)
            logs:write("warning",
                format("[libs/zip.lua] Не валидные данные файла архива. имя: %s", name))
            return nil, "backup.entry_data_invalid"
        end

        local crc = crc32(data)
        local size = #data
        local name_size = #name
        local header = LOCAL_SIGNATURE .. u16(20) .. u16(0) .. u16(0) .. u16(dos_time) .. u16(dos_date) ..
            u32(crc) .. u32(size) .. u32(size) .. u16(name_size) .. u16(0) .. name

        file:write(header, data)

        count = count + 1
        central[count] = CENTRAL_SIGNATURE .. u16(20) .. u16(20) .. u16(0) .. u16(0) .. u16(dos_time) .. u16(dos_date) ..
            u32(crc) .. u32(size) .. u32(size) .. u16(name_size) .. u16(0) .. u16(0) .. u16(0) .. u16(0) ..
            u32(0) .. u32(offset) .. name
        offset = offset + #header + size
    end

    local central_data = t_concat(central)

    file:write(central_data)
    file:write(END_SIGNATURE .. u16(0) .. u16(0) .. u16(count) .. u16(count) .. u32(#central_data) .. u32(offset) .. u16(0))
    file:close()

    local total = offset + #central_data + 22

    logs:write("info",
        format("[libs/zip.lua] Архив собран. путь: %s, файлов: %d, размер: %d",
            archive_path, count, total))

    return total
end

local exports = {}

exports.create = create
exports.crc32 = crc32

return exports