-- game/services/bots/store/list_enabled.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")

local list_enabled = function ()
    local stmt, err = sqlite:prepare([[
        SELECT b.id, b.user_id, b.model_slug, b.model_provider, b.thinking, b.run_every,
            b.notes, b.last_turn, b.last_tick_at, b.chat_seen_id, b.modules, u.username, u.count_cells
        FROM bots b
        LEFT JOIN users u ON u.id = b.user_id
        WHERE b.enabled = 1
        ORDER BY b.id ASC
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/bots/store/list_enabled.lua] Не удалось подготовить запрос активных ботов. Ошибка: %s",
                tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    local bots = {}

    for row in stmt:nrows() do
        bots[#bots + 1] = row
    end

    return bots
end

return list_enabled