# Архитектура

## Два независимых сервиса

```
                 ┌────────────────────────────────┐
   браузер ─────▶│ main  (HTTP :8080)             │
                 │ аккаунты, сессии, админка,     │
                 │ реестр игровых серверов        │
                 └──────────┬─────────────────────┘
                            │ PostgreSQL + Redis
                 ┌──────────▼─────────────────────┐
   браузер ─────▶│ game  (HTTP :8081)             │
                 │ вход в мир, игровой HTTP, WS   │
                 └──────────┬─────────────────────┘
                            │ HTTP (Bearer token)
                            ▼
                       сервис main
```

- **main** — общий сервис: пользователи, сессии, админ-панель, список миров.
  Может запускаться в нескольких экземплярах — состояние в PostgreSQL и Redis.
- **game** — один экземпляр обслуживает один игровой мир. Своя SQLite,
  аутентификации нет: всё доверие через HTTP-запросы к main с токеном игрока.
- **Запрещено** подключать файлы одного сервиса в другой (`require` между
  `main/` и `game/`). Общие данные — только через HTTP API и БД.
- game сам умеет падать fail-fast, если main недоступен (коды ошибок `main.*`).

## Поток авторизации и входа в мир

1. `POST /auth/register`, `POST /auth/login` (main) → игрок получает токен сессии
   (base64url, ≤256 символов, живёт в Redis с TTL, одна сессия на пользователя).
2. На списке миров игрок выбирает сервер → `GET /server/connect` (main) →
   main выдаёт одноразовый код авторизации (`SERVER_AUTH_CODE_TTL`, по умолчанию 180 c).
3. Браузер открывает `GET /auth/connect/:code` (game) → game вызывает
   `GET /server/auth/:code` у main, обменивает код на токен, затем
   `GET /user/profile` (Bearer token) и возвращает клиенту `{ token, user }`.
4. Браузер открывает `GET /game/connect` (game) как WebSocket upgrade.
5. Первым кадром клиент шлёт **TEXT**, сырую строку токена (ровно 43 символа).
   game проверяет его у main (`/user/profile`), вешает профиль на ws-объект.
6. Дальше все игровые сообщения — **BINARY** кадры, сериализация **LuaSer**
   (`libs/luaser` на бэкенде, `client/js/game/luaser.js` на клиенте).

## Порядок запуска (оба сервиса)

```
main.lua:
  math.randomseed(os.time())
  require("luhtp.init")          добавляет ./bin/?.so в cpath, глобали table.clear/new/unpack
  doenv("deploy/.env")           libs.env заливает переменные через FFI setenv
  ...регистрация сигналов INT/TERM/QUIT (shutdown)
  luhtp.spawn(function ()
      postgres:init() / sqlite:init()   БД раньше HTTP, внутри init вызываются миграции
      redis:init()                      (только main)
      http_server:init()                сборка luhtp-приложения, app:listen(host, port)
  end)
```

## Модель конкурентности lunet

- Один процесс = один OS-поток = одна Lua state = один event loop.
- Вся конкурентность — корутины: `luhtp.spawn(fn)`, `luhtp.sleep(ms)`.
- Каждое TCP-соединение обслуживается своей корутиной. WS-обработчик
  `/game/connect` никогда не возвращает управление — это долгоживущая корутина
  с бесконечным циклом `ws:wreceive()`.
- Блокирующие операции (`socket`, `fs`, `psql`, `channel.demand`, `signal.wait`)
  yield'ят корутину и не блокируют loop.
- **Нельзя** вызывать yield-функции внутри `pcall` — LuaJIT не умеет yield
  через pcall. Поэтому `redis:command` оборачивают в pcall снаружи
  (`pcall(redis.command, redis, ...)`), а `channel.demand/supply` в pcall не
  кладут вообще.

## Статика клиента

Встроенной раздачи статики в luhtp нет. Она реализована middleware
`rest/middleware/static.lua` (одинаково в обоих сервисах): GET-запросы,
`/` → `/index.html`, защита от path traversal (`..`, `\` → 403), файл отдаётся
`res:send_file()`, только если расширение есть в `luhtp.constants.MIME_TYPES`.
Middleware подключается до авторизационных и роутеров.

## Слои запроса (порядок исполнения в main)

```
log → cors (если HTTP_CORS=true) → static → authorization → admin → роутер → endpoint
```

В game:

```
log → cors → static → роутер (auth, game)
```

Middleware выполняются до поиска маршрута; если middleware заполнил `res.body`,
роутер пропускается (так работают static, cors-preflight и admin-защита).
