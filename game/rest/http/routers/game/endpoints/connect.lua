-- game/rest/http/routers/game/endpoints/connect.lua
local logs = require("luhtp.logs")
local websocket = require("luhtp.ws")
local messages = require("rest.ws.modules.messages")
local handle_message = require("rest.ws.modules.handle_message")
local luaser = require("libs.luaser")
local delay = require("services.grid.delay")
local view_point = require("services.grid.city.view_point")
local session = require("services.main.session")
local user_update_auth = require("services.user.update_auth")
local config = require("libs.config")
local user_check = require("services.user.check")
local user_create = require("services.user.create")
local admin_online = require("services.user.admin.online")
local tick = require("tasks.works.tick")

local max_connections_per_ip = config.get_number("WS_MAX_CONNECTIONS_PER_IP") or 4
local SERVER_ID = config.get_number("SERVER_ID")

local sesssions = {}
local ip_connections = {}

local function inc_ip(host)
    ip_connections[host] = (ip_connections[host] or 0) + 1
end

local function dec_ip(host)
    if not host then return end
    local count = ip_connections[host]
    if count and count > 0 then
        count = count - 1
        if count <= 0 then
            ip_connections[host] = nil
        else
            ip_connections[host] = count
        end
    end
end

local close_handler = function (self, code, reason)
    if self.user_id then
        admin_online.unregister(self)
        messages.close_client(self, self.user_id)
        if self.token then
            sesssions[self.token] = nil
        end
    end

    if not self.__ip_released then
        self.__ip_released = true
        dec_ip(self.host)
    end

    self:close(code, reason)
    logs:write("info",
        string.format("[rest/http/routers/game/endpoints/connect.lua] WS disconnected: %s",
            tostring(self.host)))
end

local connect = function (req, res, client_data)
    local host = req.headers["x-real-ip"] or "unknown"

    if host ~= "unknown" and (ip_connections[host] or 0) >= max_connections_per_ip then
        logs:write("warning",
            string.format("[rest/http/routers/game/endpoints/connect.lua] Too many connections from IP: %s", host))
        return res:status(429):json({code = "ws.too_many_connections"})
    end

    local ws, _, err = websocket.upgrade(req, client_data)
    if not ws then
        logs:write("warning",
            string.format("[rest/http/routers/game/endpoints/connect.lua] Expected WebSocket: %s",
                tostring(err)))
        return res:status(400):send("Expected WebSocket: " .. tostring(err))
    end

    logs:write("info",
        string.format("[rest/http/routers/game/endpoints/connect.lua] WS connected: %s",
            host))

    ws.host = host
    ws.__close_handler = close_handler

    inc_ip(host)

    local opcode, token = ws:wreceive(3000)
    if opcode and opcode == websocket.TEXT and token and #token == 43 then
        if sesssions[token] then
            sesssions[token]:__close_handler(1000, "session_replaced")
            sesssions[token] = nil
        end

        local user, err = session.get_profile(token)

        if not user then
            logs:write("warning",
                string.format("[rest/http/routers/game/endpoints/connect.lua] Main server auth error: %s, Host: %s",
                    tostring(err), host))
            return ws:__close_handler(4001, "auth_failed")
        end

        local user_id = user.id

        local telegram = type(user.telegram) == "string" and user.telegram or nil
        local tg_chat_id = type(user.tg_chat_id) == "number" and user.tg_chat_id or nil
        local is_admin = user.is_admin == true
        local is_premium = user.is_premium == true or user.is_premium == 1
        local is_guest = user.is_guest == true or user.is_guest == 1
        local username = type(user.username) == "string" and user.username or nil

        if is_guest then
            logs:write("info",
                string.format("[rest/http/routers/game/endpoints/connect.lua] Гостевое подключение, данные игрока не создаются. user_id: %s, Host: %s",
                    tostring(user_id), host))
        else
            local user_exists, check_err = user_check(user_id)
            if user_exists == nil then
                logs:write("error",
                    string.format("[rest/http/routers/game/endpoints/connect.lua] Не удалось проверить данные пользователя. user_id: %s, ошибка: %s, Host: %s",
                        tostring(user_id), tostring(check_err), host))
                return ws:__close_handler(1011, "internal_error")
            end

            if not user_exists then
                local ok_create, create_err = user_create(user_id)
                if not ok_create then
                    logs:write("error",
                        string.format("[rest/http/routers/game/endpoints/connect.lua] Не удалось создать данные пользователя. user_id: %s, ошибка: %s, Host: %s",
                            tostring(user_id), tostring(create_err), host))
                    return ws:__close_handler(1011, "internal_error")
                end
                logs:write("info",
                    string.format("[rest/http/routers/game/endpoints/connect.lua] Созданы данные пользователя. user_id: %s, Host: %s",
                        tostring(user_id), host))
            end

            local ok_update, update_err = user_update_auth(user_id, telegram, tg_chat_id, is_admin, is_premium, username)
            if not ok_update then
                logs:write("error",
                    string.format("[rest/http/routers/game/endpoints/connect.lua] Не удалось обновить данные пользователя. user_id: %s, ошибка: %s, Host: %s",
                        tostring(user_id), tostring(update_err), host))
                return ws:__close_handler(1011, "internal_error")
            end
        end

        sesssions[token] = ws

        ws.token = token
        ws.user_id = user_id
        ws.telegram = telegram
        ws.tg_chat_id = tg_chat_id
        ws.is_premium = is_premium
        ws.is_admin = is_admin
        ws.is_guest = is_guest
        ws.loaded_chunks = {}

        messages.new_client(ws, user_id)

        admin_online.register(ws, user.username or "Unknown")

        local move_duration = delay.seconds()
        local last_move = tick.get_last_move()

        local view_x, view_y, view_err

        if is_guest then
            view_x, view_y, view_err = view_point()

            if not view_x then
                logs:write("warning",
                    string.format("[rest/http/routers/game/endpoints/connect.lua] Не удалось получить точку обзора для гостя. error: %s, Host: %s",
                        tostring(view_err), host))
            end
        end

        local ok_encode, encoded = pcall(luaser.encode, {
            type = "tick_info",
            last_move = last_move,
            move_duration = move_duration,
            server_id = SERVER_ID,
            guest = is_guest and true or nil,
            view_x = view_x,
            view_y = view_y
        })

        if ok_encode and encoded then
            ws:send(websocket.BINARY, encoded)
            logs:write("info",
                string.format("[rest/http/routers/game/endpoints/connect.lua] WS: Отправлено tick_info user_id=%s last_move=%s move_duration=%d",
                    user_id, tostring(last_move), move_duration))
        else
            logs:write("error",
                string.format("[rest/http/routers/game/endpoints/connect.lua] Не удалось закодировать tick_info. user_id: %s, ошибка: %s",
                    user_id, tostring(encoded)))
        end

        logs:write("info",
            string.format("[rest/http/routers/game/endpoints/connect.lua] WS: New connect user_id=%s host=%s",
                user_id, host))

        while true do
            local opcode, data = ws:wreceive(5000)

            if (not opcode and data == "Closed") or opcode == websocket.CLOSE then
                return ws:__close_handler(1000, "client_close")
            end

            if opcode and data then
                if opcode == websocket.BINARY then
                    local ok, result = pcall(handle_message, ws, data, host)
                    if not ok then
                        logs:write("error",
                            string.format("[rest/http/routers/game/endpoints/connect.lua] Ошибка при обработке сообщения. Сообщение: %s, IP: %s, Ошибка: %s",
                                data:sub(1, 10), host, tostring(result)))
                    elseif result then
                        ws:send(websocket.BINARY, result)
                    else
                        logs:write("info",
                            string.format("[rest/http/routers/game/endpoints/connect.lua] Сообщение без ответа. Сообщение: %s, IP: %s",
                                data:sub(1, 10), host))
                    end
                elseif opcode == websocket.PING then
                    logs:write("info",
                        string.format("[rest/http/routers/game/endpoints/connect.lua] WS: PING  %s",
                            host))
                    ws:send(websocket.PONG, data)
                elseif opcode == websocket.PONG then
                    logs:write("info",
                        string.format("[rest/http/routers/game/endpoints/connect.lua] WS: Received Pong from  %s",
                            host))
                elseif opcode == websocket.CLOSE then
                    return ws:__close_handler(1000, "client_close")
                else
                    return ws:__close_handler(1000, "unsupported_opcode")
                end
            end
        end
    else
        logs:write("warning",
            string.format("[rest/http/routers/game/endpoints/connect.lua] Auth token validate error. Host: %s, Token: %s, Size: %d, Opcode: %s",
                host, tostring(token), #tostring(token), tostring(opcode)))
        return ws:__close_handler(4001, "auth_failed")
    end
end

return connect