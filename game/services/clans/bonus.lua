-- game/services/clans/bonus.lua
local THRESHOLDS = {
    { 100000, 5 },
    { 300000, 10 },
    { 900000, 15 },
    { 2700000, 20 }
} -- TODO: вынести в states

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