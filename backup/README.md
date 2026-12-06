# Сервис бекапов sWorld

Отдельный слой резервного копирования: забирает данные из `game` и `main`,
отправляет их на внешний сервер хранения и хранит там с ротацией. Написан на
Rust, systemd-юниты и скрипты управления лежат в этом каталоге.

## Архитектура

```
        game (Lua)                          main (Lua/Postgres)
  постраничный снимок sqlite            bash-скрипт backup.sh
  data/backups/game-<id>-<ts>.db        main/backups/main-<ts>.tar.gz
            │                                     │
            │ GET /internal/backup/archive        │ запуск локально
            ▼                                     ▼
                    backup-agent (Rust, этот хост)
            health main + game → нет сервиса, нет бекапа
            POST /api/backup (токен)
                              │
                              ▼
                 backup-service (Rust, внешний сервер)
                 storage/<source>/<файл> + ротация
```

`backup-service` и `backup-agent` — два независимых бинарника одной сборки.
Сервис может стоять на другом хосте (в том числе за HTTPS), агент — рядом с
`game` и `main`.

## Компоненты

### game: постраничные снимки

Задача `game/tasks/works/backup.lua` раз в `BACKUP_INTERVAL_HOURS` открывает
отдельное соединение к `SQLITE_DB_PATH` и копирует базу постранично через
`sqlite3_backup_*` (`game/db/sqlite/backup.lua`). Каждый шаг копирует
`BACKUP_PAGE_STEP` страниц и уступает планировщику `BACKUP_STEP_INTERVAL_MS`:
игра не простаивает, шаг на 64 страницы занимает единицы миллисекунд.
Копия отражает только зафиксированные транзакции, незавершённая транзакция
игры снимку не мешает.

Готовый снимок: `BACKUP_DIR/game-<SERVER_ID>-<YYYYmmdd-HHMMSS>.db`, хранится
`BACKUP_KEEP` последних файлов.

Архив (`services/backup/archive/create.lua`) собирается по запросу из последнего
снимка и всех файлов каталога `BACKUP_DATA_DIR`: `game.db`, `data/...`,
`meta.json`. Формат — zip без сжатия (`game/libs/zip.lua`), хранится
`BACKUP_ARCHIVE_KEEP` последних архивов.

HTTP-эндпоинты (закрыты `INTERNAL_SECRET`, заголовок `x-internal-token`):

| Метод | Путь | Ответ |
|---|---|---|
| GET | `/internal/backup/status` | `{active, percent, pages, pages_done, started_at, snapshot}` |
| GET | `/internal/backup/snapshot` | файл снимка `.db` |
| GET | `/internal/backup/archive` | zip-архив с базой и `data` |

```bash
curl -H "x-internal-token: $INTERNAL_SECRET" http://127.0.0.1:8081/internal/backup/status
curl -H "x-internal-token: $INTERNAL_SECRET" -o game.zip http://127.0.0.1:8081/internal/backup/archive
```

Переменные `game/deploy/.env`:

| Ключ | По умолчанию | Значение |
|---|---|---|
| `BACKUP_ENABLED` | `true` | включить задачу снимков |
| `BACKUP_DIR` | `data/backups` | каталог снимков и архивов |
| `BACKUP_DATA_DIR` | `data` | что попадает в архив кроме базы |
| `BACKUP_INTERVAL_HOURS` | `6` | период снимков, целые часы |
| `BACKUP_START_DELAY_SEC` | `300` | задержка первого снимка после старта |
| `BACKUP_PAGE_STEP` | `64` | страниц за один шаг |
| `BACKUP_STEP_INTERVAL_MS` | `200` | пауза между шагами |
| `BACKUP_KEEP` | `7` | сколько снимков хранить |
| `BACKUP_ARCHIVE_KEEP` | `3` | сколько архивов хранить |
| `BACKUP_STATE_PATH` | `data/backup.txt` | файл состояния задачи |

### main: bash-скрипт

`main/scripts/backup.sh` делает `pg_dump -Fc` (через `docker exec` в контейнер
`BACKUP_PG_CONTAINER`, иначе локальным `pg_dump`), упаковывает дамп и каталог
`data` в `main/backups/main-<YYYYmmdd-HHMMSS>.tar.gz` и печатает последней
строкой JSON:

```json
{"status":"ok","source":"main","path":"/opt/sworld9/main/backups/main-20261206-074754.tar.gz","size":4511,"created_at":1796543274,"dump":"docker"}
```

```bash
bash main/scripts/backup.sh              # бекап и ротация
bash main/scripts/backup.sh --no-rotate  # без удаления старых архивов
```

Переменные `main/deploy/.env`: `BACKUP_DIR` (`backups`), `BACKUP_KEEP` (`7`),
`BACKUP_PG_CONTAINER` (`sworld_db`).

### backup-service

Принимает архивы, проверяет токен, тип файла по сигнатуре и имя, пишет через
`.part` и переименование, держит `keep` последних файлов на каждый источник.

`service/config.env` (JSON):

| Поле | По умолчанию | Значение |
|---|---|---|
| `host` | `127.0.0.1` | адрес прослушивания |
| `port` | `9090` | порт |
| `token` | — | общий секрет с агентом, минимум 16 символов |
| `dir` | `storage` | каталог хранения |
| `keep` | `7` | сколько файлов хранить на источник |
| `max_backup_bytes` | `536870912` | максимальный размер одного бекапа |

API:

| Метод | Путь | Назначение |
|---|---|---|
| GET | `/health` | проверка живости, без токена |
| GET | `/api/backups?source=game` | список файлов, заголовок `x-backup-token` |
| POST | `/api/backup` | загрузка, заголовки `x-backup-token`, `x-backup-source`, `x-backup-name`, тело — файл |
| DELETE | `/api/backup?source=game&name=...` | удаление файла |

```bash
curl -H "x-backup-token: $TOKEN" http://127.0.0.1:9090/api/backups
curl -H "x-backup-token: $TOKEN" -H "x-backup-source: game" \
     -H "x-backup-name: game-20261206-074754.zip" \
     --data-binary @game.zip http://127.0.0.1:9090/api/backup
```

### backup-agent

Раз в `interval_minutes` проверяет `/health` у `main` и `game`. Если хотя бы один
недоступен, бекап не делается и цикл завершается. Иначе забирает архив `game`
по локальному запросу, запускает `main_backup_script`, отправляет оба файла в
`backup-service` и чистит локальный `work_dir` до `keep_local` файлов.

`agent/config.env` (JSON):

| Поле | По умолчанию | Значение |
|---|---|---|
| `service_url` | — | адрес `backup-service` |
| `token` | — | тот же, что в сервисе |
| `interval_minutes` | `360` | период цикла |
| `request_timeout_sec` | `600` | таймаут HTTP-запроса |
| `main_health_url` | — | `http://127.0.0.1:8080/health` |
| `game_health_url` | — | `http://127.0.0.1:8081/health` |
| `game_status_url` | — | `http://127.0.0.1:8081/internal/backup/status` |
| `game_archive_url` | — | `http://127.0.0.1:8081/internal/backup/archive` |
| `internal_secret` | — | `INTERNAL_SECRET` из `game/deploy/.env` |
| `main_backup_script` | — | путь к `main/scripts/backup.sh` |
| `work_dir` | `work` | локальные копии до отправки |
| `keep_local` | `2` | сколько копий оставлять локально |
| `max_backup_bytes` | `536870912` | предел размера файла |
| `run_on_start` | `true` | делать бекап сразу после старта |

## Запуск

```bash
cd backup
cp service/config.env.example service/config.env
cp agent/config.env.example agent/config.env
cargo build --release
./up.sh            # сборка, установка юнитов, enable --now
./up.sh service    # только сервис хранения
./up.sh agent      # только агент
./stop.sh          # остановить и убрать юниты
```

`up.sh` подставляет в шаблоны `deploy/*.service.in` реальный путь каталога и
пользователя (`BACKUP_USER`, по умолчанию текущий), копирует примеры
конфигурации, если их нет, и перезапускает юниты.

Агент запускает `main/scripts/backup.sh`, а тот для `pg_dump` ходит в контейнер
`sworld_db` через `docker`. Пользователь из `BACKUP_USER` должен иметь доступ к
docker (группа `docker`), иначе скрипт упадёт на `docker inspect` и бекап main не
соберётся. Без docker скрипт переключается на локальный `pg_dump`.

Без systemd (WSL, контейнер) бинарники запускаются напрямую из каталогов
`service` и `agent` — конфигурация читается из `config.env` рядом.

## Восстановление

game:

```bash
systemctl stop sworld-game
unzip -o game-<id>-<ts>.zip -d /tmp/restore
cp /tmp/restore/game.db /opt/sworld9/game/data/game.db
rm -f /opt/sworld9/game/data/game.db-wal /opt/sworld9/game/data/game.db-shm
cp -a /tmp/restore/data/. /opt/sworld9/game/data/
systemctl start sworld-game
```

main:

```bash
systemctl stop sworld-main
tar -xzf main-<ts>.tar.gz -C /tmp/restore
docker exec -i sworld_db pg_restore -U "$POSTGRES_USER" -d "$POSTGRES_DB" --clean --if-exists < /tmp/restore/postgres.dump
tar -xzf /tmp/restore/data.tar.gz -C /opt/sworld9/main
systemctl start sworld-main
```

Сроки хранения в юридических документах задаёт `main/config/retention.lua`
(`backup_retention_days`), количество файлов в хранилище — `keep` сервиса и
`BACKUP_KEEP` в сервисах игры.