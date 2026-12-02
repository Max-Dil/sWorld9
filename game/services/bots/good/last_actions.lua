-- game/services/bots/good/last_actions.lua
local logs = require("luhtp.logs")
local good_constants = require("services.bots.good.constants")
local good_read_actions = require("services.bots.good.read_actions")
local good_undone_set = require("services.bots.good.undone_set")

local last_actions = function (bot_id, count)
    if type(count) ~= "number" or count % 1 ~= 0 or count < good_constants.min_undo_count or count > good_constants.max_undo_count then
        logs:write("warning",
            string.format("[services/bots/good/last_actions.lua] Некорректное количество действий для отмены. bot_id: %s, count: %s",
                tostring(bot_id), tostring(count)))
        return nil, "bots.count_invalid"
    end

    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id <= 0 then
        logs:write("warning",
            string.format("[services/bots/good/last_actions.lua] Некорректный id бота. bot_id: %s, тип: %s",
                tostring(bot_id), type(bot_id)))
        return nil, "bots.id_invalid"
    end

    local entries, err = good_read_actions(bot_id)

    if not entries then
        return nil, err
    end

    local undone, undone_err = good_undone_set(entries)

    if not undone then
        return nil, undone_err
    end

    local picked = {}

    for i = #entries, 1, -1 do
        local entry = entries[i]

        if entry.act ~= "undo" and not undone[entry.seq] then
            picked[#picked + 1] = entry

            if #picked >= count then
                break
            end
        end
    end

    return picked
end

return last_actions