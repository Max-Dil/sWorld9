-- game/services/bots/good/undone_set.lua
local logs = require("luhtp.logs")

local undone_set = function (entries)
    if type(entries) ~= "table" then
        logs:write("warning",
            string.format("[services/bots/good/undone_set.lua] Некорректный список записей лога. тип: %s",
                type(entries)))
        return nil, "bots.entries_invalid"
    end

    local undone = {}

    for i = 1, #entries do
        local entry = entries[i]

        if entry.act == "undo" and type(entry.payload.seqs) == "table" then
            local seqs = entry.payload.seqs

            for j = 1, #seqs do
                if type(seqs[j]) == "number" then
                    undone[seqs[j]] = true
                end
            end
        end
    end

    return undone
end

return undone_set