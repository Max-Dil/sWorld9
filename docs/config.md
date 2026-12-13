# Конфигурация

## Как это работает

- Конфиг — только `.env`. Отдельных конфиг-файлов (`conf/*.json`) в сервисах
  быть не должно (правило AGENTS.md).
- `main.lua` загружает файл в начале: `local doenv = require("libs.env")`,
  `doenv("deploy/.env")` — путь относительный, поэтому сервис запускается из
  своей корневой папки (`./lunet main.lua`).
- `libs/env` парсит `KEY=value` (пропускает пустые строки и `#`-комментарии,
  снимает кавычки) и заливает переменные через FFI `setenv`.
- Чтение — из окружения через `libs/config`:

```lua
local config = require("libs.config")

local value = config.get("HTTP_HOST")              -- string | nil
local port = config.get_number("HTTP_PORT")        -- number | nil
local flag = config.get_bool("HTTP_CORS")          -- true для "true"/"1"/"yes"/"on", false, nil если не задан
```

- Рядом лежит `deploy/.env.example` с теми же ключами и безопасными значениями.
  **Любой новый ключ добавляется сразу в оба файла.**
- Паттерн fail-fast для обязательных ключей — читать при загрузке модуля и
  падать, если нет:

```lua
local conf_ttl = config.get_number("SESSION_TTL")

if not conf_ttl then
    logs:write("error", "[services/user/session/create.lua] Не удалось загрузить конфиг session из .env")
    error("Не удалось загрузить конфиг session из .env")
end
```

## Ключи main (deploy/.env.example)

```ini
HTTP_HOST=127.0.0.1
HTTP_PORT=8080
HTTP_CORS=true
RELEASE_CLIENT=false

POSTGRES_HOST=127.0.0.1
POSTGRES_PORT=5432
POSTGRES_DB=sworld
POSTGRES_USER=sworld_admin
POSTGRES_PASSWORD=change_me_strong_password
POSTGRES_SSLMODE=disable
POSTGRES_CONNECT_TIMEOUT=5
POSTGRES_MAX_CONNS=2

REDIS_HOST=127.0.0.1
REDIS_PORT=6379
REDIS_TIMEOUT_MS=1500

SESSION_TTL=86400
SESSION_KEY_PREFIX_USER=session:user:
SESSION_KEY_PREFIX_TOKEN=session:token:
SERVER_AUTH_CODE_TTL=180

CONTAINER_MEMORY_LIMIT=256M
CONTAINER_CPU_LIMIT=0.50
```

| Ключ | Кто читает |
|---|---|
| `HTTP_HOST/PORT`, `HTTP_CORS` | `rest/http/server.lua` |
| `RELEASE_CLIENT` | `rest/middleware/static.lua` — при `true` статика раздаётся из `client/release` (сборка `client/build.sh`), при отсутствии файла в release берётся из `client` |
| `POSTGRES_*` | `db/postgres/postgres.lua` → `psql.pool` |
| `REDIS_HOST/PORT/TIMEOUT_MS` | `db/redis/redis.lua` → `redis.open` |
| `SESSION_TTL`, `SESSION_KEY_PREFIX_*` | `services/user/session/create.lua` |
| `SERVER_AUTH_CODE_TTL` | `services/server/auth_temp.lua` (одноразовый код входа на игровой сервер) |
| `CONTAINER_*` | не читаются Lua-кодом, подставляются в docker-compose |

## Ключи game (deploy/.env.example)

```ini
HTTP_HOST=127.0.0.1
HTTP_PORT=8081
HTTP_CORS=true
RELEASE_CLIENT=false

MAIN_SERVER_PROTOCOL=http
MAIN_SERVER_HOST=127.0.0.1
MAIN_SERVER_PORT=8080
MAIN_SERVER_TIMEOUT_MS=5000

SQLITE_SAVE_TIME=3
SQLITE_DB_PATH=data/game.db

SQLITE_PRAGMA_JOURNAL_MODE=wal
SQLITE_PRAGMA_SYNCHRONOUS=NORMAL
SQLITE_PRAGMA_CACHE_SIZE=-200000
SQLITE_PRAGMA_TEMP_STORE=MEMORY
SQLITE_PRAGMA_BUSY_TIMEOUT=10000
SQLITE_PRAGMA_MMAP_SIZE=26214400
SQLITE_PRAGMA_FOREIGN_KEYS=ON
SQLITE_PRAGMA_AUTO_VACUUM=INCREMENTAL
SQLITE_PRAGMA_OPTIMIZE=true

WS_MAX_CONNECTIONS_PER_IP=4

MOVE_DELAY_HOURS=2
TICK_INTERVAL_MINUTES=3

GRID_SIZE=2048
SPAWN_DISTANCE=6

UNIT_UNLOCK_INTERVAL_SEC=30
UNIT_UNLOCK_STATE_PATH=data/unit_unlocks.txt
BUILD_UNLOCK_INTERVAL_SEC=60
BUILD_UNLOCK_STATE_PATH=data/build_unlocks.txt
PACTS_CLEANUP_INTERVAL_SEC=60
PACTS_CLEANUP_STATE_PATH=data/pacts.txt

MAIL_RETENTION_DAYS=7
MAIL_COST_PER_CELL=0.1
MAIL_MIN_PRICE=1
MAIL_SEND_COOLDOWN=3

CHAT_SEND_COOLDOWN=2
CHAT_RETENTION_HOURS=24
```

| Ключ | Кто читает |
|---|---|
| `HTTP_HOST/PORT`, `HTTP_CORS` | `rest/http/server.lua` |
| `RELEASE_CLIENT` | `rest/middleware/static.lua` — при `true` статика раздаётся из `client/release` (сборка `client/build.sh`), при отсутствии файла в release берётся из `client` |
| `MAIN_SERVER_*` | `services/main/request.lua` (адрес main, таймаут HTTP-запросов, дефолт 5000 мс) |
| `SQLITE_SAVE_TIME` | `db/sqlite/sqlite.lua` — период коммита большой транзакции, секунды |
| `SQLITE_DB_PATH`, `SQLITE_PRAGMA_*` | `db/sqlite/sqlite.lua` (путь и PRAGMA); `SQLITE_PRAGMA_OPTIMIZE` — выполнить `PRAGMA optimize` при закрытии БД (дефолт true) |
| `WS_MAX_CONNECTIONS_PER_IP` | `rest/http/routers/game/endpoints/connect.lua` — лимит одновременных WS-подключений с одного IP (дефолт 4) |
| `TICK_INTERVAL_MINUTES` | `tasks/works/tick.lua`, `rest/http/routers/game/endpoints/connect.lua`, `services/tick/seconds.lua` — период тика мира и таймера хода, минуты (дефолт 3) |
| `MOVE_DELAY_HOURS` | `services/grid/destroy.lua` — кулдаун удаления клетки, часы (дефолт 2) |
| `GRID_SIZE` | `services/grid/spawn/on_create.lua`, `grid/spawn/on_remove.lua` — размер мира в клетках, координаты 0..GRID_SIZE-1 (дефолт 2048) |
| `SPAWN_DISTANCE` | `services/grid/spawn/on_create.lua`, `grid/spawn/on_remove.lua` — расстояние между клетками игроков для свободного места спавна, по Чебышёву (дефолт 6) |
| `UNIT_UNLOCK_INTERVAL_SEC` | `tasks/unit_unlocks.lua` — период проверки блокировок юнитов, секунды (дефолт 30) |
| `UNIT_UNLOCK_STATE_PATH` | `tasks/unit_unlocks.lua` — файл таймера задачи: после тика пишется полный интервал, при остановке — остаток до следующего тика, при старте таймер восстанавливается |
| `BUILD_UNLOCK_INTERVAL_SEC` | `tasks/build_unlocks.lua` — период проверки блокировок зданий, секунды (дефолт 60) |
| `BUILD_UNLOCK_STATE_PATH` | `tasks/build_unlocks.lua` — файл таймера задачи (аналогично `UNIT_UNLOCK_STATE_PATH`) |
| `PACTS_CLEANUP_INTERVAL_SEC` | `tasks/pacts.lua` — период очистки истёкших заявок и закончившихся пактов, секунды (дефолт 60) |
| `PACTS_CLEANUP_STATE_PATH` | `tasks/pacts.lua` — файл таймера задачи (аналогично `UNIT_UNLOCK_STATE_PATH`) |
| `MAIL_RETENTION_DAYS`, `MAIL_COST_PER_CELL`, `MAIL_MIN_PRICE`, `MAIL_SEND_COOLDOWN` | `services/mail/*` — срок жизни сообщений почты (дни), цена за клетку дистанции, минимальная цена, кулдаун отправки (сек) |
| `CHAT_SEND_COOLDOWN` | `services/chat/send.lua` — кулдаун отправки сообщений чата, секунды (дефолт 2) |
| `CHAT_RETENTION_HOURS` | `services/chat/cleanup.lua`, `services/chat/get_history.lua` — срок жизни сообщений чата, часы (дефолт 24) |
