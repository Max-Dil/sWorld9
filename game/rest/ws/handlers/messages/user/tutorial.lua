-- game/rest/ws/handlers/messages/user/tutorial.lua
local logs = require("luhtp.logs")
local user_get_key = require("services.user.get_key")
local user_set_key = require("services.user.set_key")

local TUTORIAL_MAX_STAGE = 4

local tutorial = function (result, data, ws)
    local user_id = ws.user_id

    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/user/tutorial.lua] Некорректный user_id соединения. user_id: %s",
                tostring(user_id)))
        result.error = "user.id_invalid"
        return
    end

    local stage = data and data.stage

    if type(stage) ~= "number" or stage % 1 ~= 0 or stage < 0 or stage > TUTORIAL_MAX_STAGE then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/user/tutorial.lua] Некорректная стадия обучения. user_id: %d, stage: %s",
                user_id, tostring(stage)))
        result.error = "tutorial.stage_invalid"
        return
    end

    local current, err = user_get_key(user_id, "tutorial")

    if type(current) ~= "number" then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/user/tutorial.lua] Не удалось получить прогресс обучения. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        result.error = err or "common.player_not_found"
        return
    end

    if stage <= current then
        result.data = true
        return
    end

    local ok = user_set_key(user_id, "tutorial = ?", stage)

    if not ok then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/user/tutorial.lua] Не удалось сохранить прогресс обучения. user_id: %d, стадия: %d",
                user_id, stage))
        result.error = "user.update_failed"
        return
    end

    logs:write("info", string.format(
        "[rest/ws/handlers/messages/user/tutorial.lua] Прогресс обучения обновлён. user_id: %d, стадия: %d -> %d",
            user_id, current, stage))

    result.data = true
end

return tutorial