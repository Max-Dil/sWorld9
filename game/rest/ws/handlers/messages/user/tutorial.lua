-- game/rest/ws/handlers/messages/user/tutorial.lua
local logs = require("luhtp.logs")
local user_get_key = require("services.user.get_key")
local user_set_key = require("services.user.set_key")

local TUTORIAL_MAX_STAGE = 4
local TUTORIAL_MAX_STEP = 100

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

    local step = data and data.step

    if type(step) ~= "number" or step % 1 ~= 0 or step < 0 or step > TUTORIAL_MAX_STEP then
        logs:write("warning", string.format(
            "[rest/ws/handlers/messages/user/tutorial.lua] Некорректный шаг обучения. user_id: %d, stage: %d, step: %s",
                user_id, stage, tostring(step)))
        result.error = "tutorial.step_invalid"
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

    if stage < current then
        result.data = true
        return
    end

    local ok

    if stage == current then
        local current_step, step_err = user_get_key(user_id, "tutorial_step")

        if type(current_step) ~= "number" then
            logs:write("error", string.format(
                "[rest/ws/handlers/messages/user/tutorial.lua] Не удалось получить шаг обучения. user_id: %d, ошибка: %s",
                    user_id, tostring(step_err)))
            result.error = step_err or "common.player_not_found"
            return
        end

        if step == current_step then
            result.data = true
            return
        end

        ok = user_set_key(user_id, "tutorial_step = ?", step)

        if ok then
            logs:write("info", string.format(
                "[rest/ws/handlers/messages/user/tutorial.lua] Шаг обучения обновлён. user_id: %d, стадия: %d, шаг: %d -> %d",
                    user_id, stage, current_step, step))
        end
    else
        ok = user_set_key(user_id, "tutorial = ?, tutorial_step = ?", { stage, step })

        if ok then
            logs:write("info", string.format(
                "[rest/ws/handlers/messages/user/tutorial.lua] Прогресс обучения обновлён. user_id: %d, стадия: %d -> %d, шаг: %d",
                    user_id, current, stage, step))
        end
    end

    if not ok then
        logs:write("error", string.format(
            "[rest/ws/handlers/messages/user/tutorial.lua] Не удалось сохранить прогресс обучения. user_id: %d, стадия: %d, шаг: %d",
                user_id, stage, step))
        result.error = "user.update_failed"
        return
    end

    result.data = true
end

return tutorial