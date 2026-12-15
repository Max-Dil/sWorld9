-- game/services/chat/command/run.lua
local logs = require("luhtp.logs")
local user_get_key = require("services.user.get_key")
local restrict_check = require("services.chat.restrict.check")
local restrict_set = require("services.chat.restrict.set")
local restrict_clear = require("services.chat.restrict.clear")
local restrict_delete_messages = require("services.chat.restrict.delete_messages")
local command_duration = require("services.chat.command.duration")
local command_target = require("services.chat.command.target")

local commands = {
    ban = true,
    mute = true,
    unban = true,
    unmute = true
}

local commands_with_duration = {
    ban = true,
    mute = true
}

local run = function (admin_id, message)
    if type(admin_id) ~= "number" or admin_id % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/chat/command/run.lua] Некорректный id администратора. admin_id: %s",
                tostring(admin_id)))
        return nil, "admin.access_denied"
    end

    if type(message) ~= "string" then
        logs:write("warning", string.format(
            "[services/chat/command/run.lua] Некорректный текст команды. admin_id: %d",
                admin_id))
        return nil, "chat.command_usage"
    end

    local is_admin, admin_err = user_get_key(admin_id, "is_admin")

    if not is_admin and admin_err then
        logs:write("error", string.format(
            "[services/chat/command/run.lua] Не удалось проверить права администратора. admin_id: %d, ошибка: %s",
                admin_id, tostring(admin_err)))
        return nil, admin_err
    end

    if is_admin ~= 1 then
        logs:write("warning", string.format(
            "[services/chat/command/run.lua] Команда чата без прав администратора. admin_id: %d",
                admin_id))
        return nil, "chat.command_denied"
    end

    local parts = {}

    for token in message:gmatch("%S+") do
        parts[#parts + 1] = token
    end

    local command = parts[1]:sub(2)

    if not commands[command] then
        logs:write("warning", string.format(
            "[services/chat/command/run.lua] Неизвестная команда. admin_id: %d, command: %s",
                admin_id, tostring(command)))
        return nil, "chat.command_usage"
    end

    local target_info, target_err = command_target(parts[2])

    if not target_info then
        return nil, target_err
    end

    if target_info.id == admin_id then
        logs:write("warning", string.format(
            "[services/chat/command/run.lua] Попытка применить команду к себе. admin_id: %d",
                admin_id))
        return nil, "chat.command_self"
    end

    if target_info.is_admin then
        logs:write("warning", string.format(
            "[services/chat/command/run.lua] Попытка применить команду к администратору. admin_id: %d, target_id: %d",
                admin_id, target_info.id))
        return nil, "chat.command_admin"
    end

    if commands_with_duration[command] then
        local seconds = command_duration(parts[3])

        if not seconds then
            logs:write("warning", string.format(
                "[services/chat/command/run.lua] Некорректная длительность. admin_id: %d, token: %s",
                    admin_id, tostring(parts[3])))
            return nil, "chat.command_usage"
        end

        if command == "ban" then
            local deleted, del_err = restrict_delete_messages(target_info.id)

            if not deleted then
                return nil, del_err
            end
        end

        local until_time = os.time() + seconds
        local ok, set_err = restrict_set(target_info.id, command, until_time, admin_id)

        if not ok then
            return nil, set_err
        end

        return {
            command = command,
            user_id = target_info.id,
            username = target_info.username,
            ["until"] = until_time
        }
    end

    local kind, kind_until = restrict_check(target_info.id)

    if kind == nil and type(kind_until) == "string" then
        return nil, kind_until
    end

    if kind ~= nil and command == "unmute" and kind == "ban" then
        logs:write("warning", string.format(
            "[services/chat/command/run.lua] Игрок забанен, снятие мута невозможно. admin_id: %d, target_id: %d",
                admin_id, target_info.id))
        return nil, "chat.restrict_active"
    end

    local ok, clear_err = restrict_clear(target_info.id, admin_id)

    if not ok then
        return nil, clear_err
    end

    local until_time = 0

    if kind ~= nil and type(kind_until) == "number" then
        until_time = kind_until
    end

    return {
        command = command,
        user_id = target_info.id,
        username = target_info.username,
        ["until"] = until_time
    }
end

return run
