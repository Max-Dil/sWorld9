-- game/services/bots/good/list.lua
local logs = require("luhtp.logs")
local good_constants = require("services.bots.good.constants")
local good_read_actions = require("services.bots.good.read_actions")
local good_undone_set = require("services.bots.good.undone_set")

local list = function (bot_id, page, limit)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id <= 0 then
        logs:write("warning",
            string.format("[services/bots/good/list.lua] Некорректный id бота. bot_id: %s, тип: %s",
                tostring(bot_id), type(bot_id)))
        return nil, "bots.id_invalid"
    end

    if page ~= nil and (type(page) ~= "number" or page % 1 ~= 0 or page < 1) then
        logs:write("warning",
            string.format("[services/bots/good/list.lua] Некорректный номер страницы. bot_id: %d, page: %s",
                bot_id, tostring(page)))
        return nil, "admin.page_invalid"
    end

    if limit ~= nil and (type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1 or limit > good_constants.max_limit) then
        logs:write("warning",
            string.format("[services/bots/good/list.lua] Некорректный лимит записей. bot_id: %d, limit: %s",
                bot_id, tostring(limit)))
        return nil, "admin.limit_invalid"
    end

    page = page or good_constants.default_page
    limit = limit or good_constants.default_limit

    local entries, err = good_read_actions(bot_id)

    if not entries then
        return nil, err
    end

    local undone, undone_err = good_undone_set(entries)

    if not undone then
        return nil, undone_err
    end

    local total = #entries
    local pages = math.max(1, math.ceil(total / limit))

    if page > pages then
        page = pages
    end

    local index = total - (page - 1) * limit
    local actions = {}

    for i = 1, limit do
        if index < 1 then
            break
        end

        local entry = entries[index]

        actions[#actions + 1] = {
            seq = entry.seq,
            ts = entry.ts,
            act = entry.act,
            payload = entry.payload,
            undone = entry.act ~= "undo" and undone[entry.seq] == true
        }

        index = index - 1
    end

    return {
        total = total,
        pages = pages,
        page = page,
        limit = limit,
        actions = actions
    }
end

return list