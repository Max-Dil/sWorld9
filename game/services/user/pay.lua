-- game/services/user/pay.lua
local logs = require("luhtp.logs")
local resource_type_id = require("states.resource.type_id")
local user_fields = require("services.user.fields.constants")
local user_get_key = require("services.user.get_key")
local user_set_key = require("services.user.set_key")
local clans_progress_add = require("services.clans.progress.add")

local resource_ids = {}
for id in pairs(user_fields.columns) do
    resource_ids[#resource_ids + 1] = id
end
table.sort(resource_ids)

local pay = function (user_id, resources, energy_cost)
    if type(user_id) ~= "number" or user_id % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/user/pay.lua] user_id должен быть целым числом. user_id: %s, тип: %s",
                tostring(user_id), type(user_id)))
        return nil, "common.user_id_invalid"
    end

    local need = {}

    if resources ~= nil then
        if type(resources) ~= "table" then
            logs:write("warning",
                string.format("[services/user/pay.lua] resources должен быть таблицей. user_id: %d, тип: %s",
                    user_id, type(resources)))
            return nil, "common.amount_invalid"
        end
        for name, value in pairs(resources) do
            if resource_type_id[name] == nil then
                logs:write("warning",
                    string.format("[services/user/pay.lua] Неизвестный ресурс. user_id: %d, ресурс: %s",
                        user_id, tostring(name)))
                return nil, "common.amount_invalid"
            end
            if type(value) ~= "number" or value % 1 ~= 0 or value < 0 then
                logs:write("warning",
                    string.format("[services/user/pay.lua] Некорректное количество ресурса. user_id: %d, ресурс: %s, значение: %s",
                        user_id, tostring(name), tostring(value)))
                return nil, "common.amount_invalid"
            end
            if value > 0 then
                need[name] = value
            end
        end
    end

    if energy_cost ~= nil and (type(energy_cost) ~= "number" or energy_cost % 1 ~= 0 or energy_cost < 1) then
        logs:write("warning",
            string.format("[services/user/pay.lua] energy_cost должен быть положительным целым числом. user_id: %d, energy_cost: %s",
                user_id, tostring(energy_cost)))
        return nil, "common.amount_invalid"
    end

    if next(need) == nil and energy_cost == nil then
        logs:write("warning",
            string.format("[services/user/pay.lua] Списывать нечего. user_id: %d",
                user_id))
        return nil, "common.amount_invalid"
    end

    local select_parts = {}
    for i = 1, #resource_ids do
        select_parts[#select_parts + 1] = user_fields.columns[resource_ids[i]]
    end
    select_parts[#select_parts + 1] = "energy"

    local row, err = user_get_key(user_id, table.concat(select_parts, ", "), true)

    if not row then
        logs:write("error",
            string.format("[services/user/pay.lua] Данные игрока не найдены. user_id: %d, ошибка: %s",
                user_id, tostring(err)))
        return nil, err or "common.player_not_found"
    end

    local energy_index = #resource_ids + 1

    if energy_cost ~= nil then
        local energy = row[energy_index]
        if type(energy) ~= "number" then
            logs:write("error",
                string.format("[services/user/pay.lua] Некорректное значение энергии. user_id: %d, energy: %s",
                    user_id, tostring(energy)))
            return nil, "common.execute_failed"
        end
        if energy < energy_cost then
            logs:write("warning",
                string.format("[services/user/pay.lua] Недостаточно энергии. user_id: %d, energy: %d, требуется: %d",
                    user_id, energy, energy_cost))
            return nil, "common.not_enough_energy"
        end
    end

    for i = 1, #resource_ids do
        local name = user_fields.columns[resource_ids[i]]
        local value = need[name]
        if value ~= nil then
            local have = row[i]
            if type(have) ~= "number" then
                logs:write("error",
                    string.format("[services/user/pay.lua] Некорректное значение ресурса. user_id: %d, ресурс: %s, значение: %s",
                        user_id, name, tostring(have)))
                return nil, "common.execute_failed"
            end
            if have < value then
                logs:write("warning",
                    string.format("[services/user/pay.lua] Недостаточно ресурсов. user_id: %d, ресурс: %s, есть: %d, требуется: %d",
                        user_id, name, have, value))
                return nil, "common.not_enough_resources"
            end
        end
    end

    local set_parts = {}
    local values = {}

    for i = 1, #resource_ids do
        local value = need[user_fields.columns[resource_ids[i]]]
        if value ~= nil then
            set_parts[#set_parts + 1] = user_fields.sub[resource_ids[i]]
            values[#values + 1] = value
        end
    end

    if energy_cost ~= nil then
        set_parts[#set_parts + 1] = "energy = energy - ?"
        values[#values + 1] = energy_cost
    end

    local updated, update_err = user_set_key(user_id, table.concat(set_parts, ", "), values)

    if not updated then
        logs:write("error",
            string.format("[services/user/pay.lua] Ошибка списания. user_id: %d, ошибка: %s",
                user_id, tostring(update_err)))
        return nil, "common.deduct_failed"
    end

    local paid_parts = {}
    for i = 1, #resource_ids do
        local name = user_fields.columns[resource_ids[i]]
        paid_parts[#paid_parts + 1] = name .. ": " .. tostring(need[name] or 0)
    end
    paid_parts[#paid_parts + 1] = "energy: " .. tostring(energy_cost)

    logs:write("info",
        string.format("[services/user/pay.lua] Списание выполнено. user_id: %d, %s",
            user_id, table.concat(paid_parts, ", ")))

    if energy_cost ~= nil then
        clans_progress_add(user_id, "spend_energy", energy_cost)
    end

    return true
end

return pay