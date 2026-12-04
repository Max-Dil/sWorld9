-- game/services/user/admin/scripts/entry_name.lua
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

return entry_name