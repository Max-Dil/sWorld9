-- game/services/studio/steps.lua
local logs = require("luhtp.logs")
local sqlite = require("db.sqlite.sqlite")
local cjson = require("cjson")
local constants = require("services.studio.constants")
local is_id = require("services.studio.is_id")

local steps = function (id, offset, limit)
    if not is_id(id) then
        logs:write("warning", string.format(
            "[services/studio/steps.lua] Некорректный id сценария. id: %s, тип: %s",
                tostring(id), type(id)))
        return nil, "studio.id_invalid"
    end

    if offset ~= nil and (type(offset) ~= "number" or offset % 1 ~= 0 or offset < 0) then
        logs:write("warning", string.format(
            "[services/studio/steps.lua] Некорректное смещение шагов. id: %d, offset: %s",
                id, tostring(offset)))
        return nil, "studio.offset_invalid"
    end

    if limit ~= nil and (type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1 or limit > constants.max_steps_limit) then
        logs:write("warning", string.format(
            "[services/studio/steps.lua] Некорректный лимит шагов. id: %d, limit: %s",
                id, tostring(limit)))
        return nil, "studio.limit_invalid"
    end

    offset = offset or 0
    limit = limit or constants.default_steps_limit

    local stmt, err = sqlite:prepare("SELECT compiled FROM studio_scenarios WHERE id = ?")

    if not stmt then
        logs:write("error", string.format(
            "[services/studio/steps.lua] Не удалось подготовить запрос таймлайна. id: %d, ошибка: %s",
                id, tostring(err or sqlite:errmsg())))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(id)
    local res = stmt:step()

    if res ~= sqlite.ROW then
        logs:write("warning", string.format(
            "[services/studio/steps.lua] Сценарий не найден. id: %d, код: %s",
                id, tostring(res)))
        return nil, "studio.scenario_not_found"
    end

    local compiled_text = stmt:get_value(0)

    if compiled_text == nil or compiled_text == "" then
        logs:write("warning", string.format(
            "[services/studio/steps.lua] У сценария нет скомпилированного таймлайна. id: %d",
                id))
        return nil, "studio.not_compiled"
    end

    local ok, compiled = pcall(cjson.decode, compiled_text)

    if not ok or type(compiled) ~= "table" then
        logs:write("error", string.format(
            "[services/studio/steps.lua] Не удалось разобрать таймлайн. id: %d, ошибка: %s",
                id, tostring(compiled)))
        return nil, "studio.decode_failed"
    end

    local all = compiled.steps or {}
    local total = #all
    local page = {}

    if offset < total then
        local last = offset + limit

        if last > total then
            last = total
        end

        for i = offset + 1, last do
            page[#page + 1] = all[i]
        end
    end

    return {
        id = id,
        total = total,
        offset = offset,
        limit = limit,
        duration = compiled.duration or 0,
        background = compiled.background,
        camera = compiled.camera,
        steps = page
    }
end

return steps