-- game/services/bots/good/read_actions.lua
local logs = require("luhtp.logs")
local cjson = require("cjson")
local good_constants = require("services.bots.good.constants")
local good_path_of = require("services.bots.good.path_of")
local good_read_file = require("services.bots.good.read_file")

local read_actions = function (bot_id)
    if type(bot_id) ~= "number" or bot_id % 1 ~= 0 or bot_id <= 0 then
        logs:write("warning",
            string.format("[services/bots/good/read_actions.lua] Некорректный id бота для чтения действий. bot_id: %s, тип: %s",
                tostring(bot_id), type(bot_id)))
        return nil, "bots.id_invalid"
    end

    local old, old_err = good_read_file("logs/bot_" .. tostring(bot_id) .. ".bak.log")

    if not old then
        return nil, old_err
    end

    local current_path, path_err = good_path_of(bot_id)

    if not current_path then
        return nil, path_err
    end

    local current, current_err = good_read_file(current_path)

    if not current then
        return nil, current_err
    end

    local text

    if old == "" then
        text = current
    elseif current == "" then
        text = old
    else
        text = old .. current
    end

    if text == "" then
        return {}
    end

    if #text > good_constants.max_read then
        text = text:sub(#text - good_constants.max_read + 1)
        local cut = text:find("\n", 1, true)

        if cut then
            text = text:sub(cut + 1)
        end
    end

    local entries = {}
    local seq = 0
    local bad = 0
    local start = 1

    while start <= #text and #entries < good_constants.max_entries do
        local stop = text:find("\n", start, true)
        local line

        if stop then
            line = text:sub(start, stop - 1)
            start = stop + 1
        else
            line = text:sub(start)
            start = #text + 1
        end

        if #line > 0 then
            local ts, action_id, body = line:match("^%[(.-)%] ([%a_][%w_]*)|(.*)$")

            if ts then
                local ok, payload = pcall(cjson.decode, body)

                if ok and type(payload) == "table" then
                    seq = seq + 1
                    entries[#entries + 1] = {
                        seq = seq,
                        ts = ts,
                        act = action_id,
                        payload = payload
                    }
                else
                    bad = bad + 1
                end
            else
                bad = bad + 1
            end
        end
    end

    if bad > 0 then
        logs:write("warning",
            string.format("[services/bots/good/read_actions.lua] Часть строк лога действий не разобрана. bot_id: %d, строк: %d",
                bot_id, bad))
    end

    return entries
end

return read_actions