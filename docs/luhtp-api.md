# Справочник luhtp

Фреймворк лежит в каждом сервисе (`<сервис>/luhtp/`) и в полном исходнике в
`__luhtp/` (изменять нельзя). `require("luhtp.init")` добавляет `./bin/?.so` в
cpath, задаёт глобали `table.clear`, `table.new`, `table.unpack` и собирает
фасад: `luhtp.sleep`, `luhtp.spawn` (алиасы lunet), `luhtp.server`, `luhtp.logs`,
`luhtp.signal`, `luhtp.pool`, `luhtp.middleware`, `luhtp.request`,
`luhtp.response`, `luhtp.util`, `luhtp.router`, `luhtp.constants`, `luhtp.ws`,
`luhtp.cors`. `luhtp:close()` закрывает файловые дескрипторы логов.

## server

```lua
local app = luhtp.server:new()

app:use(fn)                          глобальный middleware, порядок = порядок use
app:get/post/put/delete/patch/head/options(path, handler)
app:group(prefix)                    прокси с теми же методами; group:group(prefix2) вкладывается
app:listen(host, port, reuse_port)   reuse_port — SO_REUSEPORT для нескольких инстансов
app:close()
```

- Обработчик вызывается `pcall(handler, req, res, client)`; возвращаемое
  значение игнорируется, ответ только через `res`.
- Максимум 8 динамических параметров на маршрут (`:a/:b/...` → `req.params`).
- Методы: GET, POST, PUT, DELETE, PATCH, HEAD, OPTIONS.
- Middleware выполняются до поиска маршрута; заполнили `res.body` — роутер
  пропускается.
- Исключение в handler → клиенту HTML 500; нет маршрута → HTML 404;
  исключение в middleware → `500 Middleware Error` + close.

## request

| Поле/метод | Что |
|---|---|
| `req.method`, `req.path`, `req.request_line`, `req.raw`, `req.body` | строка запроса |
| `req.headers` | таблица, **ключи в нижнем регистре** |
| `req.params` | динамические параметры пути |
| `req.query` | распарсенный query string |
| `req.client_data` | клиент-объект (host, port, `__tcp`) |
| `req:json()` | `cjson.decode(req.body)`; бросает исключение на битом JSON |

Cookies не парсятся — только сырой `req.headers["cookie"]`.

## response

Все методы chainable (возвращают `self`):

```lua
res:status(code)
res:set_header(key, value)
res:send(data)                        тело; Content-Type по умолчанию text/html
res:json(data)                        cjson.encode; Content-Type application/json
res:send_file(path, mime?)            чтение через lunet.fs; mime из constants.MIME_TYPES
res:close_connection()                Connection: close
res:build()                           собрать HTTP-ответ, Content-Length автоматически
```

Поля: `res.status_code`, `res.headers`, `res.body`. Поля `html`, `text`,
`redirect` **не существуют**: редирект — `res:status(302):set_header("Location", "/login"):send("")`.

## middleware

```lua
function (req, res, next)
```

- Продолжить — `next()`; прервать — заполнить `res` и не звать `next()`.
- `next()` защищён от двойного вызова.
- Данные дальше — поля на `req` (`req.user_id = ...`), locals нет.
- Возвратное значение middleware игнорируется.

## ws (luhtp/ws.lua)

Константы (на модуле и на инстансе): `CONTINUATION=0, TEXT=1, BINARY=2,
CLOSE=8, PING=9, PONG=10`. Лимит сообщения по умолчанию 4 МБ (превышение —
кадр CLOSE 1009). Fragmentation склеивается автоматически. Автоматического
ping/pong нет — PING отвечать самому (`ws:send(ws.PONG, payload)`).

```lua
local ws, protocol, err = luhtp.ws.upgrade(req, client_data, opts)
-- opts: { protocols = {"chat.v1"}, require_protocol = true, max_message_size = N }
-- при отказе в handshake ответ 101 не пишется, обработчик возвращает HTTP-ответ сам

ws:send(opcode, message)     отправка с ожиданием записи
ws:write(opcode, message)    fire-and-forget (для broadcast)
ws:receive(timeout)          opcode, payload; nil, "timeout"; nil, err при закрытии
ws:wreceive(delay)           крутит receive, игнорируя таймауты, до реального кадра
ws:close(code, reason)       код по умолчанию 1000
ws.decode_close(payload)     code, reason
ws.encode_close(code, reason)
ws.closed, ws.protocol, ws.host, ws.port
```

WS-обработчик — обычный GET-роут, внутри которого `upgrade` и бесконечный
цикл (модели open/message/close callback'ов нет). Broadcast не встроен —
свой реестр клиентов (в game это `messages.lua`).

## channel (luhtp/channel.lua)

Именованные каналы внутри **одного процесса** (общие для его корутин):
`channel.create(name)` → `ch:push(data)`, `ch:pop()`, `ch:demand()`,
`ch:supply(data)`, `ch:clear()`, `ch:close()`, `ch:is_closed()`.
Переносятся только `nil/boolean/number/string` (таблицы — через luaser/JSON
строкой). `demand/supply` нельзя вызывать внутри `pcall`. FIFO, каждое
значение доставляется одному получателю.

## thread (luhtp/thread.lua) и pool (luhtp/pool.lua)

```lua
local th = thread.create(func, ...)   отдельный OS-поток со своей Lua state
th:wait() / th:close() / th:is_closed()
local p = pool:new(asize, tsize, meta)  пул Lua-таблиц
local t = p:get()  p:free(t)            free делает table.clear
```

- `thread.create` — функция не должна иметь upvalues, аргументы только
  `nil/boolean/number/string`, модули `require` внутри функции. БД-пулы
  между потоками не переносятся.
- Основная модель — корутины, потоки нужны редко.

## signal (luhtp/signal.lua)

POSIX-сигналы процесса, не событийная шина:

```lua
luhtp.signal.register("INT", shutdown)
luhtp.signal.register("TERM", shutdown)
luhtp.signal.register("QUIT", shutdown)
```

## logs (luhtp/logs.lua)

```lua
logs:write(level, message)   оба аргумента строго строки
logs.is_debug = true         false → уровень "debug" отбрасывается
logs:close()
```

- Пишет в `logs/<level>.log`; файл создаётся по первому использованию уровня.
- Ротация при 5 МБ → `logs/<level>.bak.log`.
- Формат: `[YYYY-MM-DD %H:%M:%S] message`, запись асинхронная.
- Уровни проекта: `info`, `warning`, `error`, `access`, `debug`.

## cors (luhtp/cors.lua)

Фабрика middleware:

```lua
app:use(cors({
    origins = {"http://127.0.0.1"},
    methods = {"GET", "POST", "PUT", "DELETE", "PATCH", "OPTIONS", "HEAD"},
    headers = {"Content-Type", "Authorization", "X-Requested-With"},
    credentials = true,
    max_age = 86400,
}))
```

Preflight OPTIONS отвечает сам (`204`), заполняя body — роутер пропускается.
Без `Origin` — просто `next()`.

## psql (luhtp/psql.lua) и util, constants

```lua
local pool = psql.pool({ host=..., port=..., dbname=..., user=..., password=..., max_conns=10 })
pool:query(sql, ...)          rows, affected | nil, err, sqlstate
pool:prepare(name, sql)       true | nil, err
pool:execute(name, ...)       как query
pool:acquire()                conn (для BEGIN/COMMIT/ROLLBACK вручную)
conn:query(...)  conn:release()  pool:close()
```

```lua
util.url_decode(s)            '+' → ' ', %XX → символ
util.parse_query_string(q, out)
util.trim(s)
util.get_file_extension(name) -- ".ext"
util.file_exists(path)
```

`constants.METHODS`, `constants.STATUS_CODES`, `constants.MIME_TYPES`
(~30 расширений — используется статикой и `send_file`).

## Ограничения, о которых надо помнить

- `yield`-функции нельзя вызывать внутри `pcall` (LuaJIT): блокирующие вызовы
  (`socket`, `fs`, `psql`, `channel.demand`, C-модули) оборачивать в pcall
  снаружи — `pcall(obj.method, obj, ...)`.
- Нет cookies, redirect-хелпера, broadcast, per-route middleware.
- Хост/порт/каталог логов конфигурируются только через `.env` + код приложения,
  не через параметры luhtp.
