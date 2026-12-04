-- game/services/clans/progress/init_quests.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local constants = require("services.clans.progress.constants")

local init_quests = function (clan_id)
    for i = 1, #constants.QUEST_ORDER do
        local res, err = sqlite:execute([[
            INSERT INTO clan_quests (clan_id, quest_key, level, progress)
            VALUES (?, ?, 0, 0)
        ]], clan_id, constants.QUEST_ORDER[i])

        if res ~= sqlite.DONE then
            logs:write("error", string.format(
                "[services/clans/progress/init_quests.lua] Не удалось создать квест клана. clan_id: %d, quest_key: %s, код: %s, ошибка: %s",
                    clan_id, tostring(constants.QUEST_ORDER[i]), tostring(res), tostring(err or sqlite:errmsg())))
            return nil, "clans.create_failed"
        end
    end

    return true
end

return init_quests