-- game/rest/http/routers/game/endpoints/connect.lua
local logs = require("luhtp.logs")
local websocket = require("luhtp.ws")
local messages = require("rest.ws.modules.messages")
local handle_message = require("rest.ws.modules.handle_message")
local luaser = require("libs.luaser")
local tick_seconds = require("services.tick.seconds")
local view_point = require("services.grid.city.view_point")
local session_get_profile = require("services.main.session.get_profile")
local main_server_premium = require("services.main.server.premium")
local premium_active = require("services.premium.active")
local user_update_auth = require("services.user.update_auth")
local connections = require("rest.ws.modules.connections")
local constants = require("rest.ws.modules.constants")
local user_check = require("services.user.check")
local user_create = require("services.user.create")
local admin_online_register = require("services.user.admin.online.register")
local tick = require("tasks.works.tick")

local connect = function (req, res, client_data)
    local host = req.headers["x-real-ip"] or "unknown"

    if connections.limit_reached(host) then
        logs:write("warning",
            string.format("[game/rest/http/routers/game/endpoints/connect.lua] Too many connections from IP: %s",
                host))
        return res:status(429):json({code = "ws.too_many_connections"})
    end

    local ws, _, err = websocket.upgrade(req, client_data)
    if not ws then
        logs:write("warning",
            string.format("[game/rest/http/routers/game/endpoints/connect.lua] Expected WebSocket: %s",
                tostring(err)))
        return res:status(400):send("Expected WebSocket: " .. tostring(err))
    end

    logs:write("info",
        string.format("[game/rest/http/routers/game/endpoints/connect.lua] WS connected: %s",
            host))

    ws.host = host
    ws.__close_handler = connections.close

    connections.inc_ip(host)

    local opcode, token = ws:wreceive(3000)
    if opcode and opcode == websocket.TEXT and token and #token == 43 then
        connections.drop(token)

        local user, err = session_get_profile(token)

        if not user then
            logs:write("warning",
                string.format("[game/rest/http/routers/game/endpoints/connect.lua] Main server auth error: %s, Host: %s",
                    tostring(err), host))
            return ws:__close_handler(4001, "auth_failed")
        end

        local user_id = user.id

        local telegram = type(user.telegram) == "string" and user.telegram or nil
        local tg_chat_id = type(user.tg_chat_id) == "number" and user.tg_chat_id or nil
        local is_admin = user.is_admin == true
        local premium_flag = user.is_premium == true or user.is_premium == 1
        local premium_until = tonumber(user.premium_until)
        local is_premium, premium_err = premium_active(premium_flag, premium_until)
        local is_guest = user.is_guest == true or user.is_guest == 1
        local username = type(user.username) == "string" and user.username or nil

        if is_premium == nil then
            logs:write("error",
                string.format("[game/rest/http/routers/game/endpoints/connect.lua] Не удалось определить статус премиума. user_id: %s, ошибка: %s, Host: %s",
                    tostring(user_id), tostring(premium_err), host))
            return ws:__close_handler(1011, "internal_error")
        end

        local server_premium, server_premium_err = main_server_premium()

        if server_premium == nil then
            logs:write("error",
                string.format("[game/rest/http/routers/game/endpoints/connect.lua] Не удалось определить тип сервера, вход считается свободным. user_id: %s, ошибка: %s, Host: %s",
                    tostring(user_id), tostring(server_premium_err), host))
            server_premium = false
        end

        if server_premium and not is_premium then
            logs:write("warning",
                string.format("[game/rest/http/routers/game/endpoints/connect.lua] Премиум сервер закрыт для игрока. user_id: %s, premium_until: %s, Host: %s",
                    tostring(user_id), tostring(premium_until), host))
            return ws:__close_handler(4003, "premium_required")
        end

        if is_guest then
            logs:write("info",
                string.format("[game/rest/http/routers/game/endpoints/connect.lua] Гостевое подключение, данные игрока не создаются. user_id: %s, Host: %s",
                    tostring(user_id), host))
        else
            local user_exists, check_err = user_check(user_id)
            if user_exists == nil then
                logs:write("error",
                    string.format("[game/rest/http/routers/game/endpoints/connect.lua] Не удалось проверить данные пользователя. user_id: %s, ошибка: %s, Host: %s",
                        tostring(user_id), tostring(check_err), host))
                return ws:__close_handler(1011, "internal_error")
            end

            if not user_exists then
                local ok_create, create_err = user_create(user_id)
                if not ok_create then
                    logs:write("error",
                        string.format("[game/rest/http/routers/game/endpoints/connect.lua] Не удалось создать данные пользователя. user_id: %s, ошибка: %s, Host: %s",
                            tostring(user_id), tostring(create_err), host))
                    return ws:__close_handler(1011, "internal_error")
                end
                logs:write("info",
                    string.format("[game/rest/http/routers/game/endpoints/connect.lua] Созданы данные пользователя. user_id: %s, Host: %s",
                        tostring(user_id), host))
            end

            local ok_update, update_err = user_update_auth(user_id, telegram, tg_chat_id, is_admin, is_premium, username, premium_until)
            if not ok_update then
                logs:write("error",
                    string.format("[game/rest/http/routers/game/endpoints/connect.lua] Не удалось обновить данные пользователя. user_id: %s, ошибка: %s, Host: %s",
                        tostring(user_id), tostring(update_err), host))
                return ws:__close_handler(1011, "internal_error")
            end
        end

        connections.set(token, ws)

        ws.token = token
        ws.user_id = user_id
        ws.telegram = telegram
        ws.tg_chat_id = tg_chat_id
        ws.is_premium = is_premium
        ws.is_admin = is_admin
        ws.is_guest = is_guest
        ws.loaded_chunks = {}

        messages.new_client(ws, user_id)

        admin_online_register(ws, user.username or "Unknown")

        local move_duration = tick_seconds()
        local last_move = tick.get_last_move()

        local view_x, view_y, view_err

        if is_guest then
            view_x, view_y, view_err = view_point()

            if not view_x then
                logs:write("warning",
                    string.format("[game/rest/http/routers/game/endpoints/connect.lua] Не удалось получить точку обзора для гостя. error: %s, Host: %s",
                        tostring(view_err), host))
            end
        end

        local ok_encode, encoded = pcall(luaser.encode, {
            type = "tick_info",
            last_move = last_move,
            move_duration = move_duration,
            server_time = os.time(),
            server_id = constants.SERVER_ID,
            guest = is_guest and true or nil,
            view_x = view_x,
            view_y = view_y
        })

        if ok_encode and encoded then
            ws:send(websocket.BINARY, encoded)
            logs:write("info",
                string.format("[game/rest/http/routers/game/endpoints/connect.lua] WS: Отправлено tick_info user_id=%s last_move=%s move_duration=%d",
                    user_id, tostring(last_move), move_duration))
        else
            logs:write("error",
                string.format("[game/rest/http/routers/game/endpoints/connect.lua] Не удалось закодировать tick_info. user_id: %s, ошибка: %s",
                    user_id, tostring(encoded)))
        end

        logs:write("info",
            string.format("[game/rest/http/routers/game/endpoints/connect.lua] WS: New connect user_id=%s host=%s",
                user_id, host))

        local next_sync = os.time() + 5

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
                            string.format("[game/rest/http/routers/game/endpoints/connect.lua] Ошибка при обработке сообщения. Сообщение: %s, IP: %s, Ошибка: %s",
                                data:sub(1, 10), host, tostring(result)))
                    elseif result then
                        ws:send(websocket.BINARY, result)
                    else
                        logs:write("info",
                            string.format("[game/rest/http/routers/game/endpoints/connect.lua] Сообщение без ответа. Сообщение: %s, IP: %s",
                                data:sub(1, 10), host))
                    end
                elseif opcode == websocket.PING then
                    logs:write("info",
                        string.format("[game/rest/http/routers/game/endpoints/connect.lua] WS: PING  %s",
                            host))
                    ws:send(websocket.PONG, data)
                elseif opcode == websocket.PONG then
                    logs:write("info",
                        string.format("[game/rest/http/routers/game/endpoints/connect.lua] WS: Received Pong from  %s",
                            host))
                elseif opcode == websocket.CLOSE then
                    return ws:__close_handler(1000, "client_close")
                else
                    return ws:__close_handler(1000, "unsupported_opcode")
                end
            end

            local now = os.time()

            if now >= next_sync then
                local ok_sync, sync_encoded = pcall(luaser.encode, {
                    type = "tick_sync",
                    server_time = now,
                    last_move = tick.get_last_move(),
                    move_duration = move_duration
                })

                if ok_sync and sync_encoded then
                    ws:send(websocket.BINARY, sync_encoded)
                else
                    logs:write("error",
                        string.format("[game/rest/http/routers/game/endpoints/connect.lua] Не удалось закодировать tick_sync. user_id: %s, ошибка: %s",
                            user_id, tostring(sync_encoded)))
                end

                next_sync = now + 5
            end
        end
    else
        logs:write("warning",
            string.format("[game/rest/http/routers/game/endpoints/connect.lua] Auth token validate error. Host: %s, Token: %s, Size: %d, Opcode: %s",
                host, tostring(token), #tostring(token), tostring(opcode)))
        return ws:__close_handler(4001, "auth_failed")
    end
end

return connect