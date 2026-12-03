-- main/services/server/create.lua
local postgres = require("db.postgres.postgres")
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")

local create = function (mode, name, host, port, domain, max_players, is_premium)
    if type(mode) ~= "string" or (mode ~= "local" and mode ~= "public") then
        logs:write("warning",
            string.format("[main/services/server/create.lua] Не валидный режим. mode: %s, тип: %s",
                tostring(mode), type(mode)))
        return nil, "server.mode_invalid"
    end

    if type(name) ~= "string" then
        logs:write("warning",
            string.format("[main/services/server/create.lua] Имя не является строкой. name: %s, тип: %s",
                tostring(name), type(name)))
        return nil, "server.name_not_string"
    end

    name = name:gsub("^%s*(.-)%s*$", "%1")

    local name_len = name:len()
    if name_len < 1 or name_len > 64 then
        logs:write("warning",
            string.format("[main/services/server/create.lua] Имя должно быть от 1 до 64 символов. длина: %d",
                name_len))
        return nil, "server.name_length"
    end

    if type(host) ~= "string" or host == "" then
        logs:write("warning",
            string.format("[main/services/server/create.lua] Не валидный host. host: %s, тип: %s",
                tostring(host), type(host)))
        return nil, "server.host_invalid"
    end

    if type(port) ~= "number" or port % 1 ~= 0 or port < 1 or port > 65535 then
        logs:write("warning",
            string.format("[main/services/server/create.lua] Не валидный порт. port: %s, тип: %s",
                tostring(port), type(port)))
        return nil, "server.port_invalid"
    end

    if mode == "public" then
        if type(domain) ~= "string" then
            logs:write("warning",
                string.format("[main/services/server/create.lua] Для публичного сервера не указан домен. domain: %s, тип: %s",
                    tostring(domain), type(domain)))
            return nil, "server.domain_required"
        end

        domain = domain:gsub("^%s*(.-)%s*$", "%1"):lower()

        if domain == "" or not domain:match("^[%w%-%.]+$") then
            logs:write("warning",
                string.format("[main/services/server/create.lua] Не валидный домен. domain: %s",
                    domain))
            return nil, "server.domain_invalid"
        end
    else
        domain = nil
    end

    if max_players == nil then
        max_players = 5000
    end

    if type(max_players) ~= "number" or max_players % 1 ~= 0
        or max_players < 1 or max_players > 1000000 then
        logs:write("warning",
            string.format("[main/services/server/create.lua] Не валидный max_players. max_players: %s, тип: %s",
                tostring(max_players), type(max_players)))
        return nil, "server.max_players_invalid"
    end

    if is_premium == nil then
        is_premium = false
    end

    if type(is_premium) ~= "boolean" then
        logs:write("warning",
            string.format("[main/services/server/create.lua] Не валидный is_premium. is_premium: %s, тип: %s",
                tostring(is_premium), type(is_premium)))
        return nil, "server.is_premium_invalid"
    end

    local row, err, state = postgres:query_one([[
        INSERT INTO servers (mode, name, domain, host, port, max_players, is_premium)
        VALUES ($1, $2, $3, $4, $5, $6, $7)
        RETURNING id, mode, name, domain, host, port, max_players, is_premium, created_at
    ]], mode, name, domain, host, port, max_players, is_premium)

    if not row then
        if tostring(state) == "23505" then
            logs:write("warning",
                string.format("[main/services/server/create.lua] Домен уже занят. domain: %s",
                    tostring(domain)))
            return nil, "server.domain_taken"
        end

        logs:write("error",
            string.format("[main/services/server/create.lua] Не удалось создать сервер. mode: %s, name: %s, error: %s, sqlstate: %s",
                mode, name, tostring(err), tostring(state)))
        return nil, "server.create_failed"
    end

    local ok, err = pcall(redis.command, redis, "DEL", "servers:list")
    if not ok then
        logs:write("error",
            string.format("[main/services/server/create.lua] Ошибка Redis при очистке кэша. ошибка: %s",
                tostring(err)))
    end

    logs:write("info",
        string.format("[main/services/server/create.lua] Сервер создан. id: %s, mode: %s, name: %s",
            tostring(row.id), mode, name))

    return row
end

return create