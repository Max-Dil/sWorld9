-- game/services/grid/unit/loss.lua
local logs = require("luhtp.logs")
local unit_fields = require("services.grid.unit.fields.constants")
local unit_limit = require("states.unit.limit")
local user_set_key = require("services.user.set_key")

local loss = function (user_id, army_type, loss)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/loss.lua] user_id не является целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end

    if type(army_type) ~= "number" or army_type % 1 ~= 0 or army_type < 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/loss.lua] army_type не является корректным числом. army_type: %s, тип: %s",
                tostring(army_type), type(army_type)))
        return nil, "unit.army_type_invalid"
    end

    if type(loss) ~= "number" or loss <= 0 then
        logs:write("warning", string.format(
            "[services/grid/unit/loss.lua] loss должен быть положительным числом. loss: %s, тип: %s",
                tostring(loss), type(loss)))
        return nil, "unit.count_invalid"
    end

    if not unit_fields.columns[army_type] then
        logs:write("warning", string.format(
            "[services/grid/unit/loss.lua] Неизвестный тип армии. army_type: %d",
                army_type))
        return nil, "unit.army_type_unknown"
    end

    local ok, err = user_set_key(user_id, unit_fields.sub_max[army_type], loss)

    if not ok then
        logs:write("error", string.format(
            "[services/grid/unit/loss.lua] Ошибка списания потерь юнитов. user_id: %d, army_type: %d, loss: %s, ошибка: %s",
                user_id, army_type, tostring(loss), tostring(err)))
        return nil, err or "unit.loss_failed"
    end

    local unit_space = unit_limit[army_type]

    if type(unit_space) == "number" and unit_space > 0 then
        local freed_space = loss * unit_space

        local ok_military, mil_err = user_set_key(user_id,
            "military = MAX(military - ?, 0)", freed_space)

        if not ok_military then
            logs:write("error", string.format(
                "[services/grid/unit/loss.lua] Ошибка освобождения военного места. user_id: %d, freed_space: %s, ошибка: %s",
                    user_id, tostring(freed_space), tostring(mil_err)))
            return nil, mil_err or "unit.loss_failed"
        end
    end

    logs:write("info", string.format(
        "[services/grid/unit/loss.lua] Списаны потери юнитов. user_id: %d, army_type: %d, loss: %s",
            user_id, army_type, tostring(loss)))

    return true
end

return loss