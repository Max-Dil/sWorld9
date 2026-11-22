-- game/services/clans/bonus.lua
local THRESHOLDS = {
    { 10000, 5 },
    { 30000, 10 },
    { 90000, 15 },
    { 270000, 20 }
}

local bonus = function (bank)
    if type(bank) ~= "number" or bank < THRESHOLDS[1][1] then
        return 0, nil, THRESHOLDS[1][1]
    end

    local percent = THRESHOLDS[1][2]
    local current_threshold = THRESHOLDS[1][1]
    local next_threshold = THRESHOLDS[2] and THRESHOLDS[2][1] or nil

    for i = 1, #THRESHOLDS do
        if bank >= THRESHOLDS[i][1] then
            percent = THRESHOLDS[i][2]
            current_threshold = THRESHOLDS[i][1]
            next_threshold = THRESHOLDS[i + 1] and THRESHOLDS[i + 1][1] or nil
        end
    end

    return percent, current_threshold, next_threshold
end

return bonus