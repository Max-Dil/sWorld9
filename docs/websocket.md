# WebSocket-обработчики (сервис game)

## Устройство

Отдельного WS-сервера нет. WS поднимается внутри HTTP-сервера game:

- `GET /game/connect` (`rest/http/routers/game/endpoints/connect.lua`) —
  HTTP-обработчик, который делает `luhtp.ws.upgrade` и дальше **не возвращает
  управление**: крутит бесконечный цикл приёма кадров (доложивущая корутина lunet).
- `rest/ws/handlers/handlers.lua` — **реестр обработчиков**: поле
  `exports.<имя>` = обработчик. Имя поля = значение поля `type` входящего сообщения.
- `rest/ws/modules/handle_message.lua` — валидация, декодирование, маршрутизация по `type`.
- `rest/ws/modules/messages.lua` — реестр клиентов и push/broadcast.
- `rest/ws/modules/chunks.lua` — подписки на чанки 64×64.
- Сериализация — **LuaSer** (`libs/luaser`), общий бинарный формат с клиентом
  (`client/js/game/luaser.js`). Не JSON. Игровые сообщения — только BINARY-кадры.

## Жизненный цикл соединения

1. **Лимит на IP** до апгрейда: `WS_MAX_CONNECTIONS_PER_IP` (счётчик в памяти),
   превышение → HTTP 429 `{code = "ws.too_many_connections"}`.
2. **Upgrade**: `websocket.upgrade(req, client_data)` → ws-инстанс. На ws-объект
   вешается `ws.host` и `ws.__close_handler`.
3. **Аутентификация первым кадром**: клиент шлёт TEXT, сырой токен (ровно 43
   символа). game проверяет токен у main (`GET /user/profile`, Bearer, таймаут
   `MAIN_SERVER_TIMEOUT_MS`). Ошибка → `ws:__close_handler(4001, "auth_failed")`.
4. Повторный вход под тем же токеном закрывает старое соединение
   (`session_replaced`, код 1000).
5. Профиль вешается на ws-объект и регистрируется клиент:

```lua
sesssions[token] = ws
ws.token = token
ws.user_id = user_id
ws.telegram = user.telegram
ws.tg_chat_id = user.tg_chat_id
ws.is_premium = user.is_premium
ws.loaded_chunks = {}
messages.new_client(ws, user_id)
```

6. **Основной цикл**: `ws:wreceive(5000)` → BINARY →
   `pcall(handle_message, ws, data, host)` → результат `ws:send(websocket.BINARY, result)`.
   PING-кадр эхо-отвечается PONG. CLOSE или обрыв → close_handler.
   Любой другой opcode → закрытие `unsupported_opcode`.
7. **Закрытие** — единый `close_handler(self, code, reason)`:
   `messages.close_client(ws, user_id)` (отписка всех чанков + удаление из
   реестра) → удаление сессии → декремент IP-счётчика (флаг `__ip_released`
   против двойного декремента) → `ws:close(code, reason)` → лог.

Коды закрытия: `1000` — штатно, `4001` — ошибка аутентификации, `1009` —
превышен размер кадра (на уровне luhtp, лимит 4 МБ).

## Обработка сообщения: handle_message.lua

```lua
local handle_message = function (ws, message, host)
    local len = #message
    if len > 8192 then
        return encode_error("ws.message_too_large")
    end

    local data = luaser.decode(message)
    if not data then
        return encode_error("ws.decode_failed")
    end

    return luaser.encode(handle(ws, data))
end
```

- Лимит 8 КБ (8192 байт) на игровое сообщение: размер подобран так, что любое
  сообщение, которое может набрать клиент (письмо с телом и получателем до
  1000 символов каждый, до 4 байт UTF-8 на символ), доходит до обработчика и
  получает предметную ошибку вроде `mail.body_invalid`, а не общий лимит.
- Маршрутизация: `handlers[data.type]`. Нет `type` → `ws.type_not_found`,
  нет обработчика → `ws.handler_not_found`, исключение в обработчике →
  `ws.handler_error` (pcall внутри).
- Ответ: таблица `{ request_id, type, data | error }`. Клиент матчает ответ по
  `request_id` (pending-запросы с таймаутом 10 c) или принимает как push.
- `encoded_errors` — кеш закодированных ошибок: одинаковые ошибки не
  кодируются повторно.

## Сигнатура WS-обработчика

```lua
function (result, data, ws)
```

- `result` — таблица ответа, которую обработчик **мутирует**: пишет
  `result.data = ...` (успех) или `result.error = "..."` (ошибка).
  `result.request_id` и `result.type` уже заполнены.
- `data` — декодированное входящее сообщение `{ type, request_id, ...payload }`.
- `ws` — соединение с полями `ws.user_id`, `ws.token`, `ws.host`,
  `ws.loaded_chunks` и API luhtp (`ws:send`, `ws:write`, `ws:close`).

## Как добавить новый WS-обработчик

1. Написать сервис(ы) в `game/services/...` (см. [services.md](services.md)).
2. Создать `rest/ws/handlers/messages/<домен>/<действие>.lua`:

```lua
local grid_chunk = require("services.grid.chunk")
local chunks = require("rest.ws.modules.chunks")

local chunk = function (result, data, ws)
    local min_x, max_x = tonumber(data.min_x), tonumber(data.max_x)
    local min_y, max_y = tonumber(data.min_y), tonumber(data.max_y)

    if not min_x or not max_x or not min_y or not max_y then
        logs:write("warning", string.format(
            "[rest.ws.handlers.messages.grid.chunk] Некорректные координаты. user_id: %d",
                ws.user_id or 0))
        result.error = "grid.chunk_params_invalid"
        return
    end

    local rows, err = grid_chunk(min_x, max_x, min_y, max_y)
    if not rows then
        logs:write("error", string.format(
            "[rest.ws.handlers.messages.grid.chunk] Ошибка выборки чанка. user_id: %d, error: %s",
                ws.user_id or 0, tostring(err)))
        result.error = err or "grid.chunk_failed"
        return
    end

    chunks.subscribe(ws, chunk_key)
    ws.loaded_chunks[chunk_key] = true

    result.data = rows
end

return chunk
```

3. Зарегистрировать в `rest/ws/handlers/handlers.lua`:

```lua
exports.grid_chunk = require("rest.ws.handlers.messages.grid.chunk")
```

Маршрутизация — прямой lookup по полю `type`, поэтому клиент шлёт
`{ type = "grid_chunk", request_id = ..., min_x = ..., ... }`.

4. Валидировать в обработчике всё, что пришло от клиента; логировать каждую
   ошибку с `ws.user_id`.
5. Тяжёлое — в сервисы. Обработчик — только валидация, вызов сервиса,
   формирование `result`.

## Push и broadcast: messages.lua

```lua
messages.send(user_id, data)        -- личный push одному user_id (все его ws), BINARY
messages.send_all(data)             -- всем клиентам, BINARY
messages.send_visible(type, data, x, y)  -- подписчикам чанка 64×64 с (x, y), TEXT
```

- Таблица `data` кодируется luaser'ом автоматически; строка уходит как есть.
- `send`/`send_all`/`send_visible` — `ws:write` (неблокирующая запись) под pcall.
- `send_visible` вычисляет ключ чанка `math.floor(x/64) .. "," .. math.floor(y/64)`
  (координаты можно передать прямо в `data.x`/`data.y`), рассылает только
  подписанным через `chunks.get_subscribers_by_chunk`.
- Все push'ы со стороны сервера не имеют `request_id` — клиент обрабатывает их
  как события по полю `type`.

## Подписки на чанки: chunks.lua

```lua
chunks.subscribe(ws, chunk_key)          -- chunk_key = "x,y"; ставит и ws.loaded_chunks[chunk_key]
chunks.unsubscribe(ws, chunk_key)
chunks.unsubscribe_all(ws)               -- вызывается в close_handler автоматически
chunks.get_subscribers_by_chunk(chunk_key)
chunks.get_subscribers_by_pos(x, y)
```

`CHUNK_SIZE = 64` задублирован в `chunks.lua` и `messages.lua` (см.
[roadmap.md](roadmap.md) — известные проблемы). `ws.loaded_chunks` — обратный
индекс подписок на самом ws-объекте, инициализируется в `connect.lua`.

## LuaSer (бинарный протокол)

- `luaser.encode(value)` → бинарная строка; `luaser.decode(str)` → значение.
- Поддерживает nil, boolean, number (в т.ч. int64/uint64), string, array, map,
  смешанные таблицы. Версия протокола `luaser.VERSION = 1`.
- Формат общий с клиентским `client/js/game/luaser.js` — менять формат можно
  только одновременно в обеих реализациях.
- `luaser.decode` возвращает `nil` на битых данных — всегда проверяй.

## Клиентская сторона (как шлёт клиент)

- `sendAsyncMessage(type, payload)` в `client/js/game/websockets.js`:
  `LuaSer.encode({ type, request_id, ...payload })`, `request_id = crypto.randomUUID()`.
- Ответы матчатся по `request_id` (таймаут 10 c); сообщения без `request_id`
  обрабатываются как push-события.
- Ошибки вида `common.*`, `auth.*`, `main.*` → клиент рвёт соединение и
  редиректит на index.html — такие коды возвращать только при действительно
  фатальных случаях.

## Чек-лист: новая WS-фича

1. Сервис(ы) в `game/services/` — валидация, БД, логи, коды ошибок.
2. Обработчик в `rest/ws/handlers/messages/<домен>/<действие>.lua`.
3. Регистрация `exports.<тип>` в `handlers.lua`.
4. Push-рассылка изменений через `messages.send_visible` (или `send`/`send_all`).
5. Новый ключ `.env` (если нужен) — сразу в `deploy/.env.example`.
6. Клиент: новый `type` в `websockets.js` + матчинг ответа/события.
