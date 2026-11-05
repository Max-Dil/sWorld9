# sWorld9

Браузерная MMO-стратегия на LuaJIT, lunet и собственном веб-фреймворке luhtp.

> Проект находится в активной разработке. Готова инфраструктура аккаунтов,
> авторизации, сессий, списка миров и админ-панели. Игровой мир, экономика,
> войска, рынок и веб-сокеты пока не реализованы. Описание игровых механик
> находится в [GAME.md](GAME.md), правила разработки — в [AGENTS.md](AGENTS.md).

## Содержание

- [Архитектура](#архитектура)
- [Структура репозитория](#структура-репозитория)
- [Модули сервиса main](#модули-сервиса-main)
- [Модули сервиса game](#модули-сервиса-game)
- [Поток авторизации](#поток-авторизации)
- [HTTP API](#http-api)
- [Данные и Redis](#данные-и-redis)
- [Конфигурация](#конфигурация)
- [Требования](#требования)
- [Развёртывание](#развёртывание)
- [Запуск](#запуск)
- [Запуск нескольких игровых серверов](#запуск-нескольких-игровых-серверов)
- [Systemd](#systemd)
- [Nginx и HTTPS](#nginx-и-https)
- [Логи и диагностика](#логи-и-диагностика)
- [Текущее состояние и планы](#текущее-состояние-и-планы)

## Архитектура

Проект разделён на два независимых бэкенд-сервиса:

```text
                 ┌────────────────────────────┐
   браузер ─────▶│ main  (HTTP, порт 8080)    │
                 │ аккаунты, сессии, админка, │
                 │ реестр игровых серверов    │
                 └──────────┬─────────────────┘
                            │ PostgreSQL
                            │ Redis
                            │
                 ┌──────────▼─────────────────┐
   браузер ─────▶│ game  (HTTP, порт 8081)    │
                 │ вход в мир, игровой API    │
                 │ в будущем: мир, WS, задачи │
                 └──────────┬─────────────────┘
                            │ HTTP к main
                            ▼
                       сервис main
```

- **main** — общий сервис. Хранит пользователей, сессии, список миров и
  выполняет административные операции. Может запускаться в нескольких
  экземплярах: состояние хранится в PostgreSQL и Redis, а не в памяти процесса.
- **game** — игровой сервис. Каждый экземпляр обслуживает один игровой мир.
  Сейчас умеет принимать временный код от main, обменивать его на сессию,
  получать профиль игрока и раздавать статику. Не имеет собственной БД и
  обращается к main по HTTP.
- Сервисы **не должны импортировать код друг друга**. Общие данные передаются
  только через HTTP API и БД.
- `luhtp` — собственный веб-фреймворк, копия лежит внутри каждого сервиса.
  Менять его нельзя.

### Технологии

- **LuaJIT** — язык и рантайм.
- **lunet** — сетевой рантайм и HTTP-сервер; запускается бинарником `./lunet`.
- **luhtp** — маршрутизация, middleware, запросы/ответы, WebSocket, пулы,
  PostgreSQL-клиент, Redis-клиент и логирование.
- **PostgreSQL** — постоянное хранилище пользователей и серверов.
- **Redis** — сессии, временные коды авторизации и кэш списка серверов.
- **cjson**, **httpc**, **redis**, **ws_frame**, **ws_tools** — нативные модули
  из `bin/`.
- **captcha** — отдельный подпроект с собственной капчей; в текущей версии
  sWorld9 ещё не подключён к регистрации.

## Структура репозитория

```text
sWorld9/
├── main/                  общий сервис
│   ├── main.lua           точка входа
│   ├── client/            HTML/CSS/JS клиента main
│   ├── db/                PostgreSQL и Redis
│   ├── deploy/            .env.example и docker-compose для PostgreSQL
│   ├── libs/              конфиг, env, crypto, base64, uuid, xss
│   ├── logs/              журналы
│   ├── luhtp/             копия веб-фреймворка
│   ├── rest/              HTTP-сервер, роутеры, middleware
│   ├── services/          бизнес-логика и работа с БД
│   ├── tasks/             фоновые задачи (пока пусто)
│   ├── bin/               нативные модули
│   └── lunet              бинарник lunet
├── game/                  игровой сервис
│   ├── main.lua           точка входа
│   ├── client/            HTML/CSS/JS клиента мира
│   ├── deploy/            .env.example
│   ├── libs/              конфиг, env, uuid, генераторы, luaser
│   ├── logs/              журналы
│   ├── luhtp/             копия веб-фреймворка
│   ├── rest/              HTTP-сервер, роутеры, middleware
│   ├── services/main/     HTTP-клиент к main
│   ├── states/            статические данные мира (пока пусто)
│   ├── tasks/             фоновые задачи мира (пока пусто)
│   ├── bin/               нативные модули
│   └── lunet              бинарник lunet
├── captcha/               git-submodule с модулем капчи
├── __old/                 старая версия игры (только для справки)
├── __luhtp/               исходники фреймворка (только для справки)
├── GAME.md                игровой дизайн
└── AGENTS.md              правила разработки
```

Каталоги `bin/`, бинарник `lunet`, `.env`, `*.db` и логи исключены из git
через `.gitignore`. Их нужно подготовить на сервере отдельно.

## Модули сервиса main

### Точка входа

- `main/main.lua` — загружает `deploy/.env`, инициализирует PostgreSQL, Redis и
  HTTP-сервер, регистрирует обработчики `SIGINT`, `SIGTERM`, `SIGQUIT` и
  корректно закрывает соединения.

### HTTP

- `rest/http/server.lua` — создаёт приложение luhtp, подключает middleware,
  CORS, `/health`, статику и роутеры.
- `rest/http/routers/auth/` — регистрация и вход.
- `rest/http/routers/user/` — профиль и привязка Telegram.
- `rest/http/routers/server/` — список миров, подключение к миру и обмен
  временного кода.
- `rest/http/routers/admin/` — управление пользователями и мирами.

### Middleware

- `rest/middleware/log.lua` — пишет access-лог в формате, близком к nginx.
- `rest/middleware/static.lua` — раздаёт файлы из `client/`, запрещает выход за
  пределы каталога (`..`, `\`) и проверяет MIME-тип.
- `rest/middleware/authorization.lua` — читает `Authorization: Bearer <token>`,
  проверяет сессию в Redis и заполняет `req.user_id` и `req.token`.
- `rest/middleware/admin.lua` — для путей `/admin` и `/admin/...` требует
  авторизацию и флаг `is_admin`.

### Сервисы

- `services/user/create.lua` — регистрация: проверка ника и пароля, PBKDF2-SHA256
  (6767 итераций), соль, запись в PostgreSQL.
- `services/user/get_id.lua` — поиск пользователя по нику.
- `services/user/get_data.lua` — профиль пользователя по id.
- `services/user/verify.lua` — проверка пароля с постоянным временем сравнения.
- `services/user/list.lua` — постраничный список пользователей с поиском,
  сортировкой и фильтрами для админки.
- `services/user/set_flags.lua` — изменение `is_admin` и `is_premium`.
- `services/user/remove.lua` — удаление пользователя.
- `services/user/telegram_update.lua` — привязка Telegram и `tg_chat_id`.
- `services/user/session/create.lua` — создаёт сессию, вытесняет предыдущую
  сессию пользователя и хранит токен в Redis с TTL.
- `services/user/session/get_id.lua` — проверяет токен и возвращает `user_id`.
- `services/user/session/get_token.lua` — выдаёт активный токен пользователя.
- `services/user/session/end.lua` — завершает сессию.
- `services/server/create.lua` — создаёт запись мира (`local` или `public`).
- `services/server/update.lua` — обновляет параметры мира.
- `services/server/remove.lua` — удаляет мир.
- `services/server/get_list.lua` — список миров с кэшем Redis на 60 секунд.
- `services/server/auth_temp.lua` — создаёт одноразовый код для перехода в мир.
- `services/server/temp_auth.lua` — атомарно забирает код из Redis и обменивает
  его на сессию.
- `services/admin/is_admin.lua` — проверка флага администратора.

### База данных

- `db/postgres/postgres.lua` — пул соединений, `query`, `query_one`, `prepare`,
  `execute`, `acquire`, `transaction`, `ping`, `close`.
- `db/postgres/migration.lua` — автоматические миграции при старте: таблицы
  `users` и `servers` и их индексы.
- `db/redis/redis.lua` — подключение к Redis, команда `command` и `close`.

### Библиотеки

- `libs/env.lua` — загрузка `.env` в переменные окружения через `setenv`.
- `libs/config.lua` — `config.get`, `config.get_number`, `config.get_bool`.
- `libs/scram_pbkdf2.lua` — обёртка над `bin/libscram_pbkdf2.so`.
- `libs/base64.lua` — base64url-кодирование без паддинга.
- `libs/uuid.lua` — генерация UUID v4-подобных токенов.
- `libs/xss.lua` — экранирование HTML, проверка UTF-8 и опасных конструкций.

### Клиент

`client/index.html` — лендинг, `login.html` — вход, `register.html` —
регистрация, `menu.html` — выбор мира и профиль, `admin.html` — админ-панель.
JS-модули находятся в `client/js/pages/`, статика раздаётся самим luhtp.

## Модули сервиса game

- `main.lua` — загружает `deploy/.env`, запускает HTTP-сервер и обработчики
  сигналов.
- `rest/http/server.lua` — HTTP-сервер, CORS, `/health`, статика и роутер
  авторизации.
- `rest/http/routers/auth/endpoints/connect.lua` — принимает одноразовый код,
  обменивает его через main и возвращает токен и профиль игрока.
- `rest/http/routers/auth/endpoints/profile.lua` — проверяет `Bearer`-токен
  через main и возвращает профиль.
- `rest/middleware/log.lua` — access-лог.
- `rest/middleware/static.lua` — раздача клиента мира.
- `services/main/request.lua` — HTTP-клиент к main с таймаутом, проверкой URL,
  токена и ограничением размера ответа.
- `services/main/session.lua` — обмен кода на токен и получение профиля.
- `libs/config.lua`, `libs/env.lua` — конфигурация.
- `libs/uuid.lua`, `libs/generate_name.lua`, `libs/hex_color.lua` — генераторы
  для будущего мира.
- `libs/luaser.lua` — компактная бинарная сериализация для будущих сетевых
  сообщений.
- `client/` — страница входа в мир. После получения токена он сохраняется в
  браузере.

Каталоги `states/` и `tasks/` зарезервированы под будущие статические данные
мира и фоновые задачи (добыча ресурсов, тики, ИИ и т. п.).

## Поток авторизации

1. Игрок регистрируется в main: `POST /auth/register`.
2. Игрок входит в main: `POST /auth/login` и получает токен сессии.
3. В меню игрок выбирает мир и нажимает «Играть».
4. Клиент вызывает `GET /server/connect` с `Authorization: Bearer <token>`.
5. main создаёт одноразовый код в Redis с TTL `SERVER_AUTH_CODE_TTL` и
   возвращает его клиенту.
6. Клиент открывает игровой сервер по адресу `/index.html?code=<code>`.
7. game вызывает `GET /auth/connect/:code`, а main атомарно забирает код из
   Redis и возвращает токен сессии.
8. game запрашивает у main `GET /user/profile` с этим токеном.
9. Клиент сохраняет токен и в дальнейшем передаёт его в `Authorization`.

Код одноразовый: повторный обмен завершится ошибкой. При новом входе старый
токен пользователя удаляется, поэтому активна только одна сессия.

## HTTP API

### main

| Метод | Путь | Авторизация | Описание |
|---|---|---|---|
| GET | `/health` | нет | Проверка живости сервиса |
| POST | `/auth/register` | нет | Регистрация: `username`, `password` |
| POST | `/auth/login` | нет | Вход: `identifier`, `password`; возвращает `token` |
| GET | `/server/all` | нет | Список миров |
| GET | `/server/connect` | Bearer | Создать одноразовый код для входа в мир |
| GET | `/server/auth/:code` | нет | Обменять код на токен сессии |
| GET | `/user/profile` | Bearer | Профиль текущего пользователя |
| POST | `/user/telegram` | Bearer | Обновить `telegram` и/или `tg_chat_id` |
| GET | `/admin/servers` | Bearer + admin | Список миров |
| POST | `/admin/servers` | Bearer + admin | Создать мир |
| PUT | `/admin/servers/:id` | Bearer + admin | Изменить мир |
| DELETE | `/admin/servers/:id` | Bearer + admin | Удалить мир |
| GET | `/admin/users` | Bearer + admin | Список пользователей с фильтрами |
| PUT | `/admin/users/:id` | Bearer + admin | Изменить флаги или Telegram |
| DELETE | `/admin/users/:id` | Bearer + admin | Удалить пользователя |
| GET | `/admin/users/:id/session` | Bearer + admin | Активная сессия пользователя |
| DELETE | `/admin/users/:id/session` | Bearer + admin | Завершить сессию пользователя |

`GET /admin/users` поддерживает `page`, `limit`, `search`, `sort_by`,
`sort_order`, `is_admin`, `is_premium`.

### game

| Метод | Путь | Авторизация | Описание |
|---|---|---|---|
| GET | `/health` | нет | Проверка живости сервиса |
| GET | `/auth/connect/:code` | нет | Обмен кода main на сессию |
| GET | `/auth/profile` | Bearer | Профиль игрока через main |

## Данные и Redis

### PostgreSQL

Таблица `users`:

- `id`, `username`, `password_hash`, `salt`
- `telegram`, `tg_chat_id`
- `is_premium`, `is_admin`
- `created_at`

Таблица `servers`:

- `id`, `mode` (`local` или `public`), `name`, `domain`
- `host`, `port`, `max_players`, `is_premium`
- `created_at`

Миграции идемпотентны и выполняются автоматически при успешном подключении main
к PostgreSQL.

### Ключи Redis

- `session:user:<user_id>` — текущий токен пользователя.
- `session:token:<token>:user_id` — обратный индекс токена.
- `server:auth:code:<code>` — одноразовый код перехода в мир.
- `servers:list` — кэш списка миров на 60 секунд.

Префиксы сессий настраиваются через `SESSION_KEY_PREFIX_USER` и
`SESSION_KEY_PREFIX_TOKEN`.

## Конфигурация

Каждый сервис читает `.env` из своей папки `deploy/`. Файл загружается в
`main.lua` через `require("libs.env")` и `doenv("deploy/.env")`, после чего
значения читаются через `libs/config`. Запускать сервис нужно из корня его
каталога, иначе `.env` не найдётся.

```bash
cp main/deploy/.env.example main/deploy/.env
cp game/deploy/.env.example game/deploy/.env
```

### main

| Переменная | Назначение |
|---|---|
| `HTTP_HOST`, `HTTP_PORT` | Адрес и порт HTTP-сервера |
| `HTTP_CORS` | Включить CORS для локальной разработки |
| `POSTGRES_HOST`, `POSTGRES_PORT` | Адрес PostgreSQL |
| `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD` | База и учётные данные |
| `POSTGRES_SSLMODE` | Режим SSL PostgreSQL |
| `POSTGRES_CONNECT_TIMEOUT` | Таймаут подключения, секунды |
| `POSTGRES_MAX_CONNS` | Размер пула соединений |
| `REDIS_HOST`, `REDIS_PORT` | Адрес Redis |
| `REDIS_TIMEOUT_MS` | Таймаут Redis, миллисекунды |
| `SESSION_TTL` | Время жизни сессии, секунды |
| `SESSION_KEY_PREFIX_USER` | Префикс ключа пользователя |
| `SESSION_KEY_PREFIX_TOKEN` | Префикс ключа токена |
| `SERVER_AUTH_CODE_TTL` | Время жизни кода перехода в мир, секунды |
| `CONTAINER_MEMORY_LIMIT`, `CONTAINER_CPU_LIMIT` | Лимиты PostgreSQL в docker-compose |

### game

| Переменная | Назначение |
|---|---|
| `HTTP_HOST`, `HTTP_PORT` | Адрес и порт игрового HTTP-сервера |
| `HTTP_CORS` | Включить CORS для локальной разработки |
| `MAIN_SERVER_PROTOCOL` | `http` или `https` |
| `MAIN_SERVER_HOST`, `MAIN_SERVER_PORT` | Адрес сервиса main |
| `MAIN_SERVER_TIMEOUT_MS` | Таймаут запросов к main |

Файлы `.env` с реальными секретами нельзя коммитить. В репозитории должны
оставаться только безопасные значения в `.env.example`.

## Требования

- Linux x86_64.
- `lunet` — бинарник, встроенный LuaJIT-рантайм. Должен лежать в каталоге
  сервиса и запускаться как `./lunet main.lua`.
- Нативные модули в `main/bin/` и `game/bin/`:
  - `cjson.so`, `httpc.so`, `redis.so`, `ws_frame.so`, `ws_tools.so`;
  - `libscram_pbkdf2.so` — только для main;
  - `lsqlite3.so` — присутствует в game на будущее.
- PostgreSQL 16 (можно поднять из `main/deploy/docker-compose.yml`).
- Redis 6/7.
- Системная библиотека `libhiredis-dev` — требуется модулю `redis.so`.
- Для сборки окружения при необходимости:
  `build-essential`, `cmake`, `libluajit-5.1-dev`, `libuv1-dev`.

Проверка, что бинарники на месте:

```bash
ls -la main/lunet main/bin game/lunet game/bin
```

## Развёртывание

### 1. Клонирование

```bash
git clone --recurse-submodules <repo-url> sWorld9
cd sWorld9
# если репозиторий уже склонирован без сабмодулей:
git submodule update --init --recursive
```

### 2. Системные зависимости

```bash
sudo apt update
sudo apt install -y postgresql-client redis-server libhiredis-dev
```

`redis-server` можно заменить на отдельный контейнер Redis:

```bash
docker run -d --name sworld_redis \
  --restart unless-stopped \
  -p 127.0.0.1:6379:6379 \
  redis:7-alpine
```

### 3. PostgreSQL

Из каталога `main`:

```bash
docker compose -f deploy/docker-compose.yml up -d
docker compose -f deploy/docker-compose.yml ps
```

Compose поднимает только PostgreSQL. Redis запускается отдельно, как показано
выше, либо устанавливается системным пакетом. Параметры базы берутся из
`main/deploy/.env`.

Миграции выполняются автоматически при старте main. Отдельного шага
`migrate` нет.

### 4. Настройка окружения

```bash
cp main/deploy/.env.example main/deploy/.env
cp game/deploy/.env.example game/deploy/.env
```

Обязательно замените:

- `POSTGRES_PASSWORD` на длинный случайный пароль;
- адреса и порты, если БД и Redis находятся на других хостах;
- `MAIN_SERVER_HOST` и `MAIN_SERVER_PORT` в game, если main запущен не на
  `127.0.0.1:8080`.

### 5. Первый администратор

Отдельной команды создания администратора пока нет. После регистрации первого
пользователя выдайте ему флаг вручную:

```bash
docker exec -it sworld_db psql -U sworld_admin -d sworld \
  -c "UPDATE users SET is_admin = TRUE WHERE username = 'your_username';"
```

После этого пользователь сможет войти в `admin.html`.

### 6. Запуск сервисов

main:

```bash
cd main
./lunet main.lua
```

game (во втором терминале):

```bash
cd game
./lunet main.lua
```

Проверка:

```bash
curl http://127.0.0.1:8080/health
curl http://127.0.0.1:8081/health
```

Ожидаемый ответ: `{"status":"ok"}`.

### 7. Добавление игрового мира

1. Откройте `http://127.0.0.1:8080/admin.html`.
2. Войдите под администратором.
3. Создайте сервер с типом `local`:
   - `name` — произвольное имя мира;
   - `host` — адрес, доступный из браузера (например, `127.0.0.1`);
   - `port` — порт game (например, `8081`);
   - `max_players` — лимит игроков.
4. Для типа `public` дополнительно нужен домен. Он используется для HTTPS и
   проверки `/health` из меню.

## Запуск

Главная команда запуска любого сервиса:

```bash
./lunet main.lua
```

Она должна выполняться из корня сервиса (`main/` или `game/`), потому что:

- `lunet` и `bin/` лежат рядом с `main.lua`;
- `.env` загружается по относительному пути `deploy/.env`;
- статика раздаётся из относительного каталога `client/`;
- логи пишутся в относительный каталог `logs/`.

Остановка — `Ctrl+C` или `SIGTERM`. Обработчики сигналов закрывают HTTP-сервер,
БД и пул соединений.

## Запуск нескольких игровых серверов

Каждый экземпляр game — отдельный каталог с собственной копией `lunet`, `bin/`,
`client/` и `deploy/.env`. Имена миров и адреса хранятся в main, поэтому
экземпляры не знают друг о друге.

```bash
cp -a game game-2
cd game-2
# измените HTTP_PORT, например на 8082
# при необходимости измените адрес main
./lunet main.lua
```

Затем добавьте мир в админ-панели main с `host` и `port` нового экземпляра.
Количество экземпляров main не ограничено, если они используют одну БД и один
Redis.

## Systemd

Пример для main: `/etc/systemd/system/sworld-main.service`

```ini
[Unit]
Description=sWorld9 main service
After=network.target postgresql.service redis-server.service

[Service]
Type=simple
User=sworld
Group=sworld
WorkingDirectory=/opt/sworld9/main
ExecStart=/opt/sworld9/main/lunet main.lua
Restart=always
RestartSec=3
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
```

Пример для game: `/etc/systemd/system/sworld-game.service`

```ini
[Unit]
Description=sWorld9 game service
After=network.target sworld-main.service
Requires=sworld-main.service

[Service]
Type=simple
User=sworld
Group=sworld
WorkingDirectory=/opt/sworld9/game
ExecStart=/opt/sworld9/game/lunet main.lua
Restart=always
RestartSec=3
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
```

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now sworld-main sworld-game
sudo journalctl -u sworld-main -f
sudo journalctl -u sworld-game -f
```

## Nginx и HTTPS

HTTP-серверы luhtp не terminating TLS. Для публичного доступа ставьте Nginx или
другой reverse proxy.

Пример для main (`nesworld.ru`):

```nginx
server {
    listen 80;
    server_name nesworld.ru;

    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_buffering off;
    }
}
```

Пример для игрового мира (`world1.nesworld.ru`):

```nginx
server {
    listen 80;
    server_name world1.nesworld.ru;

    location / {
        proxy_pass http://127.0.0.1:8081;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_buffering off;
    }
}
```

После настройки прокси:

- в админке main укажите мир с `mode=public` и нужным `domain`;
- в `HTTP_CORS` для production лучше поставить `false`, а CORS настроить на
  прокси;
- для HTTPS используйте `certbot` или другой менеджер сертификатов;
- заголовок `X-Real-IP` используется в логах сервисов.

## Логи и диагностика

Каждый сервис пишет в свой каталог `logs/`:

- `access.log` — HTTP-запросы;
- `info.log` — успешные операции и события;
- `warning.log` — некорректные запросы и отказы доступа;
- `error.log` — ошибки БД, Redis, HTTP и внутренние исключения.

При достижении 5 МБ файл переименовывается в `*.bak.log`, а запись начинается
заново.

Типовые проблемы:

| Симптом | Причина и решение |
|---|---|
| `Error open file: deploy/.env` | Сервис запущен не из своего корня |
| `module 'redis' not found` | Нет `bin/redis.so` или не установлен `libhiredis-dev` |
| `postgres: not connected` | Неверные `POSTGRES_*`, БД не запущена |
| `Error create postgres pool` | Проверьте хост, порт, пароль и `pg_hba.conf` |
| `redis: not connected` | Redis не запущен или неверный `REDIS_*` |
| `500` при регистрации | Смотрите `logs/error.log` и миграции |
| `401` при `/server/connect` | Токен отсутствует, истёк или заменён новым входом |
| `403` в админке | У пользователя нет `is_admin` |
| Клиент обращается не туда | В JS указан `http://127.0.0.1:8080`; для другого хоста нужен прокси или правка `API_BASE` |

## Текущее состояние и планы

Реализовано:

- регистрация, вход и PBKDF2-хеширование паролей;
- сессии в Redis с одной активной сессией на пользователя;
- временные одноразовые коды для перехода из main в game;
- получение профиля игрока в game через main;
- реестр миров, премиум-флаги и лимит игроков;
- админ-панель: пользователи, сессии, фильтры, сортировка, мира;
- автоматические миграции PostgreSQL;
- статика, CORS, health-check, access-логи и ротация логов;
- клиентские страницы входа, регистрации, меню и админки.

Ещё не реализовано:

- игровой мир 2048×2048, клетки, здания, ресурсы и тики;
- войска, бои, перемещение, вассалы и войны;
- рынок и экономика;
- WebSocket-соединение и игровой протокол;
- собственные БД игровых миров и фоновые задачи;
- подключение модуля `captcha` к регистрации;
- тесты и CI;
- балансировка и автоматическая регистрация игровых серверов.

Игровой дизайн подробно описан в [GAME.md](GAME.md). Порядок работы с
кодовой базой и ограничения по `luhtp`, `captcha` и `__old` — в
[AGENTS.md](AGENTS.md).
