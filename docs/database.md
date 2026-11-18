# Базы данных

- **main** — PostgreSQL (пул `luhtp.psql`) + Redis (C-модуль `bin/redis.so`).
- **game** — SQLite через lsqlite3 (`bin/lsqlite3.so`), файл `data/game.db`, WAL.

## PostgreSQL (main/db/postgres)

Синглтон-модуль `db/postgres/postgres.lua`. Методы: `init`, `query`,
`query_one`, `prepare`, `execute`, `acquire`, `transaction`, `ping`, `close`.
`init()` в конце вызывает миграции. Нет пула → `nil, "db.postgres_not_connected"`.

### Запросы

```lua
local rows, err, sqlstate = postgres:query([[
    SELECT id, username FROM users WHERE id = $1
]], user_id)

local row, err, sqlstate = postgres:query_one([[
    INSERT INTO servers (mode, name, host, port)
    VALUES ($1, $2, $3, $4)
    RETURNING id, mode, name, host, port, created_at
]], mode, name, host, port)
```

- Параметры позиционные `$1..$n`.
- `query` → таблица строк (каждая — таблица `имя_колонки = значение`) либо
  `nil, err, sqlstate`.
- `query_one` → первая строка либо `nil`. **Пустой результат и ошибка оба
  дают `nil`** — различай по `err`/`sqlstate` (у пустого результата оба falsy).
- `sqlstate` — строка SQLSTATE; уникальное нарушение — `"23505"`
  (пример: `services/user/create.lua` → `user.nickname_taken`).
- Ошибка запроса уже залогирована внутри обёртки; сервисный код логирует
  доменный смысл ошибки.
- Prepared: `postgres:prepare(name, sql)` → `true|nil, err`;
  `postgres:execute(name, ...)` → как `query`.

### Транзакции

```lua
local result, err = postgres:transaction(function (conn)
    local row, err, state = conn:query("UPDATE users SET ... WHERE id = $1 RETURNING ...", id)
    if not row then
        return nil, "user.update_failed"
    end
    return row
end)
```

Контракт `transaction(fn)`:

- `fn` получает соединение из пула (`conn:query(...)`, не `postgres:query`).
- `fn` вернула falsy → **ROLLBACK**, наружу `nil, ferr or "transaction aborted"`.
  То есть откат из кода сервиса — просто `return nil, "код"` внутри `fn`.
- Исключение в `fn` → pcall ловит, ROLLBACK.
- Успех → COMMIT и возврат значения `fn`.
- `conn:release()` выполняется всегда.

### Миграции (main/db/postgres/migration.lua)

- Идемпотентные `CREATE TABLE IF NOT EXISTS` / `CREATE INDEX IF NOT EXISTS`,
  каждая таблица через `postgres:query`, при ошибке — `return nil, err, state`.
- Вызываются автоматически в конце `postgres:init()`.
- Версий схемы нет — новые таблицы/колонки добавляются в тот же файл.

Схема main: `users` (id, username UNIQUE, password_hash, salt, telegram,
tg_chat_id, is_premium, is_admin, created_at), `servers` (mode CHECK
local/public, name, domain с частичным UNIQUE, host, port, max_players,
is_premium, created_at).

## Redis (main/db/redis)

Обёртка над C-модулем. Одна точка входа — variadic `command`:

```lua
local ok, result, err = pcall(redis.command, redis, "GET", key)
local ok, result, err = pcall(redis.command, redis, "SETEX", key, ttl, value)
```

- Вызов **всегда** оборачивается в `pcall(redis.command, redis, ...)` —
  C-модуль бросает исключения, а yield внутри pcall запрещён.
- Атомарные составные операции — через `EVAL` Lua-скрипта
  (пример — `services/user/session/create.lua`: удаление старых ключей +
  `SETEX` новых одним скриптом).
- Ключи сессии: `session:user:<id>` → token и `session:token:<token>:user_id`
  → user_id, обе с `SESSION_TTL`. Одна сессия на пользователя.
- Кэш списка серверов: ключ `servers:list`, инвалидируется DEL-ом при
  изменении (`services/server/create.lua`).

## SQLite (game/db/sqlite)

Синглтон `db/sqlite/sqlite.lua` над lsqlite3. Ключевое:

- **Prepared statements кешируются по тексту SQL** — `sqlite:prepare(sql)`
  переиспользует statement (после `reset()`), писать SQL одинаковыми строками.
- PRAGMA настраиваются из `SQLITE_PRAGMA_*` (WAL, synchronous=NORMAL,
  busy_timeout=10000, foreign_keys=ON и т.д.).
- **Большая транзакция**: после миграций открывается вечный `BEGIN;`, фон-корутина
  коммитит каждые `SQLITE_SAVE_TIME` секунд и снова открывает `BEGIN;`.
  Все записи между коммитами атомарны. `close()` делает финальный COMMIT.

### Формат чтения

```lua
local stmt, err = sqlite:prepare([[
    SELECT cells.user_id, cells.wood, cities.city_name
    FROM cells
    LEFT JOIN cities ON cities.x = cells.x AND cities.y = cells.y
    WHERE cells.x = ? AND cells.y = ?
]])
if not stmt then
    return nil, "common.prepare_failed"
end

stmt:bind_values(x, y)
local res = stmt:step()

if res == sqlite.ROW then
    local row = stmt:get_named_values()
elseif res == sqlite.DONE then
    return nil, "grid.cell_data_not_found"
else
    return nil, "common.execute_failed"
end
```

- `sqlite.ROW = 100`, `sqlite.DONE = 101` (константы продублированы на объекте).
- Читалки: `stmt:get_named_values()` (таблица имя→значение), `stmt:get_values()`
  (массив), `stmt:get_value(0)` (одна колонка), `for row in stmt:nrows()`
  (много строк, например `services/grid/chunk.lua`).

### Формат записи

```lua
local res = sqlite:execute([[
    UPDATE users SET wood = wood - ?, stone = stone - ?
    WHERE id = ?
]], need_wood, need_stone, user_id)

if res ~= sqlite.DONE then
    return nil, "common.deduct_failed"
end
```

`sqlite:execute(sql, ...)` = prepare + bind_values + step, подходит для
INSERT/UPDATE/DELETE. `sqlite:exec(sql)` — без параметров (DDL, PRAGMA,
SAVEPOINT). `sqlite:changes()` — число изменённых строк.

### Транзакции (game/services/transaction.lua)

```lua
local ok, err = transaction("services/grid/build/create.lua", tx_callback)
```

- Внутри — `SAVEPOINT <name>`; `callback` сигнализирует ошибку через
  `error(tx_error)`, тогда `ROLLBACK TO SAVEPOINT` + `RELEASE`; вложенный
  вызов внутри транзакции просто pcall.
- Паттерн использования — переменная замыкания с кодом ошибки:

```lua
local tx_error
local tx_callback = function ()
    ...
    if not stmt then
        tx_error = "common.prepare_failed"
        error(tx_error)
    end
    ...
end

local ok, err = transaction("services/grid/build/create.lua", tx_callback)
if not ok then
    return nil, "build.create_failed"
end
```

Применяют: `grid/remove.lua`, `grid/cell/create.lua`, `grid/cell/remove.lua`,
`grid/build/create.lua`, `grid/build/remove.lua`, `grid/build/upgrade.lua`,
`grid/build/downgrade.lua`.

### Миграции (game/db/sqlite/migration.lua)

- Идемпотентные `CREATE TABLE IF NOT EXISTS`, любая ошибка — `error()` (фатально).
- Схема game: `users` (id = user_id из main, ресурсы, лимиты, энергия, счётчики
  построек/юнитов, capital_X/Y, color, ideology), `cells` (PK (x, y), user_id,
  invader_id, army_id, ресурсы, build_type/build_level, army_type/army_count,
  build_timer, unit_timer), `cities` (PK (x, y), city_name), `spawn_places`
  (PK (x, y)) — свободные места спавна: позиции в ровно `SPAWN_DISTANCE`
  (Чебышёв) от ближайшей клетки; пересчитываются инкрементально в
  `services/grid/spawn/on_create.lua` / `on_remove.lua` при создании и удалении
  клетки в одной транзакции с ней, вся геометрия считается в SQL
  (recursive CTE + индекс по PK `cells`).
- Почта: `conversations` (id, kind: direct/system, created_at),
  `conversation_members` (PK (conversation_id, user_id), unread,
  last_read_at), `messages` (id, conversation_id, sender_id, from_name, kind:
  message/attack, subject, body, data, created_at, expires_at).
- Чат: `chat_messages` (id, sender_id, message, type: user/system,
  created_at) — общий чат мира, хранится `CHAT_RETENTION_HOURS` часов
  (чистка в `services/chat/cleanup.lua` при каждом 100-м сообщении и в
  ежедневной задаче `tasks/works/stats.lua`).
- Индексы на user_id/invader_id/army_id и частичные по `build_timer`/
  `unit_timer` (`WHERE ... IS NOT NULL`) — под периодическую обработку таймеров.

## Конвенции по БД

- Сервис получает данные только через БД-модуль своего сервиса; код БД между
  сервисами не шарится.
- Ошибки подготовки/выполнения — `common.prepare_failed`, `common.execute_failed`,
  `common.deduct_failed`; отсутствие строки — `common.player_not_found`,
  `grid.cell_data_not_found`.
- Динамические имена колонок (пример — `SELECT count_build_<name> ...` в
  `grid/build/buy.lua`) собираются из `states.*`-конфигов, значения всегда
  через bind, никогда не конкатенация пользовательских данных.
- `set_key`-сервисы (`user/set_key.lua`, `grid/set_key.lua`) — «патч» одной
  колонки: `set_clause` вшивается в SQL строкой, значения — через bind.
