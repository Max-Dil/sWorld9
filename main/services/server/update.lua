-- main/services/server/update.lua
local postgres = require("db.postgres.postgres")
local redis = require("db.redis.redis")
local logs = require("luhtp.logs")

local update = function (server_id, fields)
    if type(server_id) ~= "number" or server_id % 1 ~= 0 or server_id < 1 then
        logs:write("warning",
            string.format("[main/services/server/update.lua] Не валидный server_id. server_id: %s, тип: %s",
                tostring(server_id), type(server_id)))
        return nil, "server.server_id_invalid"
    end

    if type(fields) ~= "table" then
        logs:write("warning", "[main/services/server/update.lua] Поля не переданы")
        return nil, "server.fields_required"
    end

    local existing, err, state = postgres:query_one([[
        SELECT id, mode, name, domain, host, port, max_players, is_premium FROM servers WHERE id = $1
    ]], server_id)

    if not existing then
        logs:write("warning",
            string.format("[main/services/server/update.lua] Сервер не найден. server_id: %d, error: %s, sqlstate: %s",
                server_id, tostring(err), tostring(state)))
        return nil, "server.not_found"
    end

    local mode = existing.mode
    local name = existing.name
    local domain = existing.domain
    local host = existing.host
    local port = existing.port
    local max_players = existing.max_players
    local is_premium = existing.is_premium

    if fields.mode ~= nil then
        if type(fields.mode) ~= "string" or (fields.mode ~= "local" and fields.mode ~= "public") then
            logs:write("warning",
                string.format("[main/services/server/update.lua] Не валидный режим. mode: %s, тип: %s",
                    tostring(fields.mode), type(fields.mode)))
            return nil, "server.mode_invalid"
        end
        mode = fields.mode
    end

    if fields.name ~= nil then
        if type(fields.name) ~= "string" then
            logs:write("warning", "[main/services/server/update.lua] Имя не является строкой")
            return nil, "server.name_not_string"
        end
        fields.name = fields.name:gsub("^%s*(.-)%s*$", "%1")
        local fields_name_len = fields.name:len()
        if fields_name_len < 1 or fields_name_len > 64 then
            logs:write("warning",
                string.format("[main/services/server/update.lua] Имя должно быть от 1 до 64 символов. длина: %d",
                    fields_name_len))
            return nil, "server.name_length"
        end
        name = fields.name
    end

    if fields.host ~= nil then
        if type(fields.host) ~= "string" or fields.host == "" then
            logs:write("warning", "[main/services/server/update.lua] Не валидный host")
            return nil, "server.host_invalid"
        end
        host = fields.host
    end

    if fields.port ~= nil then
        if type(fields.port) ~= "number" or fields.port % 1 ~= 0
            or fields.port < 1 or fields.port > 65535 then
            logs:write("warning",
                string.format("[main/services/server/update.lua] Не валидный порт. port: %s, тип: %s",
                    tostring(fields.port), type(fields.port)))
            return nil, "server.port_invalid"
        end
        port = fields.port
    end

    if fields.max_players ~= nil then
        if type(fields.max_players) ~= "number" or fields.max_players % 1 ~= 0
            or fields.max_players < 1 or fields.max_players > 1000000 then
            logs:write("warning", "[main/services/server/update.lua] Не валидный max_players")
            return nil, "server.max_players_invalid"
        end
        max_players = fields.max_players
    end

    if fields.is_premium ~= nil then
        if type(fields.is_premium) ~= "boolean" then
            logs:write("warning", "[main/services/server/update.lua] Не валидный is_premium")
            return nil, "server.is_premium_invalid"
        end
        is_premium = fields.is_premium
    end

    if mode == "public" then
        if fields.domain ~= nil then
            if type(fields.domain) ~= "string" then
                logs:write("warning", "[main/services/server/update.lua] Домен не является строкой")
                return nil, "server.domain_not_string"
            end

            domain = fields.domain:gsub("^%s*(.-)%s*$", "%1"):lower()

            if domain == "" or not domain:match("^[%w%-%.]+$") then
                logs:write("warning",
                    string.format("[main/services/server/update.lua] Не валидный домен. domain: %s",
                        domain))
                return nil, "server.domain_invalid"
            end
        end

        if not domain or domain == "" then
            logs:write("warning",
                string.format("[main/services/server/update.lua] Для публичного сервера требуется домен. server_id: %d",
                    server_id))
            return nil, "server.domain_required"
        end
    else
        domain = nil
    end

    local row, uerr, ustate = postgres:query_one([[
        UPDATE servers
        SET mode = $2, name = $3, domain = $4, host = $5, port = $6, max_players = $7, is_premium = $8
        WHERE id = $1
        RETURNING id, mode, name, domain, host, port, max_players, is_premium, created_at
    ]], server_id, mode, name, domain, host, port, max_players, is_premium)

    if not row then
        if tostring(ustate) == "23505" then
            logs:write("warning",
                string.format("[main/services/server/update.lua] Домен уже занят. domain: %s",
                    tostring(domain)))
            return nil, "server.domain_taken"
        end

        logs:write("error",
            string.format("[main/services/server/update.lua] Не удалось обновить сервер. server_id: %d, error: %s, sqlstate: %s",
                server_id, tostring(uerr), tostring(ustate)))
        return nil, "server.update_failed"
    end

    local ok, err = pcall(redis.command, redis, "DEL", "servers:list")
    if not ok then
        logs:write("error",
            string.format("[main/services/server/update.lua] Ошибка Redis при очистке кэша. ошибка: %s",
                tostring(err)))
    end

    logs:write("info",
        string.format("[main/services/server/update.lua] Сервер обновлён. id: %s, mode: %s, name: %s",
            tostring(row.id), mode, name))

    return row
end

return update