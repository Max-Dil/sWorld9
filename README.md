# sWorld9

Браузерная MMO-стратегия на LuaJIT, lunet и собственном веб-фреймворке luhtp.

> Проект находится в активной разработке. Работают аккаунты, сессии, капча,
> email-рассылка, реестр миров, рейтинг, админ-панели и игровой мир: клетки,
> здания, юниты, вассалы, пакты, кланы, внутриигровая почта, чат, рынок, квесты,
> ИИ-помощник и ИИ-боты. Правила игры — в [GAME.md](GAME.md), правила
> разработки — в [AGENTS.md](AGENTS.md), документация для разработчиков —
> в [docs/](docs/README.md).

## Содержание

- [Архитектура](#архитектура)
- [Структура репозитория](#структура-репозитория)
- [Сервис main](#сервис-main)
- [Сервис game](#сервис-game)
- [Сервис email](#сервис-email)
- [Сервис telegram](#сервис-telegram)
- [Сервис captcha](#сервис-captcha)
- [Сервис sound](#сервис-sound)
- [Сервис бекапов](#сервис-бекапов)
- [Поток авторизации и входа в мир](#поток-авторизации-и-входа-в-мир)
- [Привязка почты и сброс пароля](#привязка-почты-и-сброс-пароля)
- [Рейтинг игроков](#рейтинг-игроков)
- [HTTP API](#http-api)
- [WebSocket-протокол](#websocket-протокол)
- [Данные и Redis](#данные-и-redis)
- [Конфигурация](#конфигурация)
- [Требования](#требования)
- [Развёртывание](#развёртывание)
- [Запуск](#запуск)
- [Тестирование](#тестирование)
- [Запуск нескольких игровых серверов](#запуск-нескольких-игровых-серверов)
- [Systemd](#systemd)
- [Nginx и HTTPS](#nginx-и-https)
- [Логи и диагностика](#логи-и-диагностика)
- [Разработка](#разработка)
- [Текущее состояние](#текущее-состояние)

## Архитектура

Четыре независимых backend-сервиса. Страницы клиентов раздают сами сервисы
main и game.

```text
 браузер ───────▶ ┌──────────────────────────────────┐
 (main/client)   │ main             HTTP :8080      │
                 │ аккаунты, сессии, капча, почта,  │
                 │ реестр миров, рейтинг, админка,  │
                 │ согласия 152-ФЗ, премиум         │
                 └──┬────────────┬────────────┬─────┘
                    │            │            │ HTTP
               PostgreSQL      Redis          ▼
                                        ┌──────────┐  ┌───────────┐
                                        │ email    │  │ captcha   │
                                        │ :9087    │  │ :8090     │
                                        └──────────┘  └───────────┘

 браузер ───────▶ ┌──────────────────────────────────┐
 (game/client)   │ game          HTTP + WS :8081    │  один экземпляр —
                 │ клетки, здания, юниты, кланы,    │  один мир
                 │ рынок, почта, квесты, ИИ, премиум│
                 └──┬───────────────────────┬───────┘
                    │ SQLite                │ HTTP, токен игрока
                    ▼                       ▼
              data/game.db             сервис main
                    │
                    │ HTTP
                    ▼
              ┌──────────┐
              │ telegram │
              │ :7555    │
              └──────────┘
```

- **main** — общий сервис. Аккаунты, сессии, капча, привязка почты и сброс
  пароля, реестр миров, рейтинг игроков, админ-панель, согласия 152-ФЗ,
  премиум на срок. Может запускаться в нескольких экземплярах: состояние
  хранится в PostgreSQL и Redis, а не в памяти процесса.
- **game** — игровой сервис. Каждый экземпляр обслуживает один мир и хранит
  его в собственной SQLite. Собственной аутентификации нет: токен игрока
  проверяется запросом к main. Проверяет тип премиум-сервера через внутренний
  эндпоинт main с `x-internal-token`.
- **email** — микросервис на Rust. Отправляет письма через SMTP по запросу
  main (коды подтверждения).
- **telegram** — микросервис на Rust. Бот и отправка уведомлений в Telegram
  по запросу game: атака, восстание вассала, новый ход, изгнание из клана.
  Игрок узнаёт свой `chat_id` у бота и вводит его в профиле.
- **captcha** — закрытый сервис капчи на LuaJIT и luhtp, подключён как
  git-submodule. main проверяет токены через его HTTP API.
- Сервисы **не импортируют код друг друга**. Общие данные передаются только
  через HTTP API и БД.
- `luhtp` — собственный веб-фреймворк, копия лежит в `main/luhtp/` и
  `game/luhtp/`. Менять его нельзя.

### Технологии

- **LuaJIT** — язык и рантайм. Один процесс — один поток и один event loop,
  конкурентность на корутинах.
- **lunet** — сетевой рантайм: сокеты, HTTP, WebSocket. Запускается бинарником
  `./lunet main.lua`.
- **luhtp** — маршрутизация, middleware, запросы и ответы, WebSocket, пулы,
  клиенты PostgreSQL и Redis, логирование.
- **PostgreSQL** — хранилище main: пользователи, миры, рейтинги, consents.
- **Redis** — сессии, одноразовые коды, лимиты, кэш списка миров.
- **SQLite** (lsqlite3) — хранилище мира в game: режим WAL, одна длинная
  транзакция с коммитом раз в `SQLITE_SAVE_TIME` секунд, пул подготовленных
  запросов.
- **LuaSer** — бинарная сериализация игровых сообщений: `game/libs/luaser.lua`
  на сервере и `game/client/js/game/luaser.js` на клиенте.
- **Rust** (tiny_http, lettre) — сервис email.
- **Нативные модули** в `bin/`: `cjson.so`, `httpc.so`, `ws_frame.so`,
  `ws_tools.so`, а также `redis.so` и `libscram_pbkdf2.so` в main и
  `lsqlite3.so` в game.
- **Клиент** — HTML5, CSS3 и JavaScript без фреймворков. Переводы ru и en
  лежат в `client/js/i18n/locales/`.

## Структура репозитория

```text
sWorld9/
├── main/                  общий сервис (LuaJIT)
│   ├── main.lua           точка входа
│   ├── client/            клиент main: HTML, CSS, JS, i18n, res/, privacy.html, term.html, robots.txt, sitemap.xml
│   ├── config/            legal.lua, legal/privacy.txt, legal/terms.txt, retention.lua
│   ├── db/                postgres/ и redis/
│   ├── deploy/            .env.example и docker-compose для PostgreSQL
│   ├── libs/              конфиг, env, uuid, xss, random_code, cookie, fingerprint и др.
│   ├── logs/              журналы
│   ├── luhtp/             копия веб-фреймворка
│   ├── rest/              HTTP-сервер, роутеры, middleware
│   ├── services/          бизнес-логика: user, server, admin, consent, email, captcha, liders, logs
│   ├── tasks/             очистка неактивных аккаунтов, очистка журналов, premium_expire
│   ├── tools/legal/       render.lua — сборка privacy.html и term.html
│   ├── bin/               нативные модули
│   └── lunet              бинарник lunet
├── game/                  игровой сервис (LuaJIT)
│   ├── main.lua           точка входа
│   ├── client/            игровой клиент: index, game, admin-*, res/, premium.css/js
│   ├── config/            retention.lua
│   ├── db/sqlite/         обёртка SQLite и миграции
│   ├── deploy/            .env.example
│   ├── libs/              конфиг, env, luaser, uuid, language и др.
│   ├── logs/              журналы
│   ├── luhtp/             копия веб-фреймворка
│   ├── rest/http/         вход в мир и WebSocket /game/connect
│   ├── rest/ws/           обработчики сообщений и модули WebSocket
│   ├── scripts/           Lua-скрипты, сохранённые из админ-панели мира
│   ├── services/          grid, user, clans, mail, market, pacts, quests, ai, bots, premium
│   ├── states/            таблицы баланса
│   ├── tasks/             фоновые задачи мира
│   ├── data/              база мира и файлы состояния задач
│   ├── bin/               нативные модули
│   └── lunet              бинарник lunet
├── email/                 микросервис рассылки (Rust)
├── telegram/              микросервис бота и уведомлений Telegram (Rust)
├── captcha/               git-submodule с сервисом капчи
├── sound/                 микросервис генерации звука и музыки (Python)
├── tests/                 стенд интеграционных тестов (Node.js)
├── docs/                  документация для разработчиков
├── .agents/               роли ИИ-агентов и порядок их работы
├── sound_source/          исходники звуков игры (JSON-пресеты синтеза, движок, промт музыки)
├── GAME.md                игровой дизайн
├── AGENTS.md              правила разработки
└── commit.bat             add, commit и push в develop одной командой
```

Каталоги `bin/`, бинарник `lunet`, файлы `.env`, `*.db`, логи и
`client/release` исключены из git через `.gitignore`. Их нужно подготовить на
сервере отдельно.

## Сервис main

### Точка входа

`main/main.lua` загружает `deploy/.env`, инициализирует PostgreSQL (внутри
выполняются миграции), Redis, HTTP-сервер и фоновые задачи, регистрирует
обработчики `SIGINT`, `SIGTERM`, `SIGQUIT` и корректно закрывает соединения.

### HTTP

- `rest/http/server.lua` — собирает приложение luhtp. Порядок слоёв: access-лог,
  CORS (при `HTTP_CORS=true`), `/health`, admin_static, static, authorization,
  admin, затем роутеры.
- `rest/http/captcha_guard.lua` — общая проверка капчи для эндпоинтов.
- `rest/http/error_status.lua` — соответствие кодов ошибки и HTTP-статусов.
- `rest/http/routers/auth/` — регистрация, вход, гостевая сессия, статус
  капчи, сброс пароля, выдача сессионного `admin_key`.
- `rest/http/routers/server/` — список миров, код входа в мир, обмен кода на
  токен, рейтинг игроков, гейт премиум-сервера (`server.premium_required`).
- `rest/http/routers/user/` — профиль, Telegram, выход, привязка почты.
- `rest/http/routers/admin/` — управление пользователями и мирами.
- `rest/http/routers/consent/` — `/consent/cookie`, `/consent/status`,
  `/consent/accept`.
- `rest/http/routers/internal/` — приём отчётов рейтинга от сервисов game,
  `server_info` (тип премиум-сервера, `x-internal-token`).

### Middleware

- `rest/middleware/log.lua` — access-лог в формате, близком к nginx.
- `rest/middleware/static.lua` — раздаёт файлы из `client/`, запрещает выход за
  пределы каталога (`..`, `\`) и проверяет MIME-тип. При `RELEASE_CLIENT=true`
  сначала ищет файл в `client/release/`.
- `rest/middleware/admin_static.lua` — отдаёт `admin.html` и его JS и CSS
  только администраторам (по cookie `auth_token`), остальным отвечает 404.
- `rest/middleware/authorization.lua` — читает `Authorization: Bearer <token>`,
  проверяет сессию в Redis и заполняет `req.user_id` и `req.token`.
- `rest/middleware/admin.lua` — для путей `/admin` и `/admin/...` требует
  авторизацию, флаг `is_admin` и сессионный `admin_key` из cookie;
  заголовок `X-Admin-Key` и localStorage больше не работают.

### Сервисы

- `services/user/` — регистрация, проверка пароля (PBKDF2-SHA256, 6767
  итераций), профиль, email, Telegram, флаги, удаление, список для админки,
  лимиты регистраций и гостевых сессий, `age_check` (16 лет), `premium/expire`.
  `services/user/session/` — сессии в Redis: одна активная сессия на пользователя.
- `services/server/` — реестр миров, одноразовый код входа, обмен кода на токен,
  кэш списка миров в Redis на 60 секунд, `server/premium.lua` (гейт премиум-сервера).
- `services/admin/` — проверка флага администратора, `issue_key` (сессионный
  `admin_key` в HttpOnly cookie), `verify_key` (привязка к user_id/IP/User-Agent),
  `verify_master` (проверка `ADMIN_KEY` при входе).
- `services/consent/` — запись, статус, отзыв согласия, гостевая запись,
  cookie, версия политики, согласие на телеметрию капчи.
- `services/captcha/` — проверка токена капчи и доверенные адреса.
- `services/email/` — коды подтверждения, тикеты, лимиты, отправка писем через
  сервис email.
- `services/liders/` — приём отчётов рейтинга (`report/`) и доска лидеров
  (`board/`).
- `services/logs/cleanup.lua` — очистка журналов по `retention.lua`.

### База данных

- `db/postgres/postgres.lua` — пул соединений, `query`, `query_one`, `prepare`,
  `execute`, `acquire`, `transaction`, `ping`, `close`.
- `db/postgres/utils/migration.lua` — идемпотентные миграции при старте
  (таблица `consents`, поля `consent_*` в `users`, `premium_until` с индексом).
- `db/redis/redis.lua` — подключение к Redis, команда `command` и `close`.

### Библиотеки

- `libs/config.lua` — `config.get`, `config.get_number`, `config.get_bool`.
- `libs/env.lua` — загрузка `.env` в переменные окружения.
- `libs/scram_pbkdf2.lua` — обёртка над `bin/libscram_pbkdf2.so`.
- `libs/random_code.lua` — цифровые коды и токены из `/dev/urandom`.
- `libs/json_body.lua` — разбор JSON-тела запроса.
- `libs/browser.lua` — проверка, что запрос похож на браузер.
- `libs/parse_id.lua` — разбор целого идентификатора из строки запроса.
- `libs/cookie.lua` — установка HttpOnly/Secure/SameSite cookie.
- `libs/fingerprint.lua` — отпечаток User-Agent для привязки админ-ключа.
- `libs/uuid.lua`, `libs/base64.lua`, `libs/xss.lua`, `libs/safe_equal.lua`,
  `libs/mask.lua`, `libs/mask_email.lua`, `libs/validate_email.lua`.

### Фоновые задачи

- `tasks/workers/cleanup_inactive.lua` — удаляет неактивные аккаунты. Период
  `CLEANUP_INTERVAL` секунд, порциями по `CLEANUP_BATCH_SIZE`, неактивным
  считается аккаунт без входа дольше `inactive_account_days` дней из
  `config/retention.lua`.
- `tasks/workers/cleanup_logs.lua` — очистка журналов по срокам из `retention.lua`.
- `tasks/workers/premium_expire.lua` — раз в час снимает истёкший премиум.

### Клиент

`client/index.html` — лендинг, `login.html` — вход, `register.html` —
регистрация (дата рождения), `menu.html` — выбор мира, профиль, привязка почты
и Telegram, `admin.html` — админка (премиум на срок), `developers.html` —
разработчики, `privacy.html` и `term.html` — юридические страницы. Скрипты
страниц лежат в `client/js/pages/`, виджет капчи — в `client/js/captcha.js`.
Клиент обращается к API main по относительным путям. В подвалах и меню —
ссылки на политику, условия и порядок возврата; реклама премиума гостям не
показывается.

## Сервис game

### HTTP

- `rest/http/server.lua` — HTTP-сервер: access-лог, CORS, admin_static, static,
  `/health`, роутеры auth и game.
- `rest/http/routers/auth/endpoints/connect.lua` — принимает одноразовый код
  main, обменивает его на токен и возвращает токен с профилем игрока.
- `rest/http/routers/auth/endpoints/profile.lua` — проверяет `Bearer`-токен
  через main и возвращает профиль.
- `rest/http/routers/game/endpoints/online.lua` — количество игроков онлайн.
- `rest/http/routers/game/endpoints/connect.lua` — WebSocket-соединение
  `/game/connect`; при премиум-сервере без премиума закрывает WS кодом
  `4003 premium_required`.
- `rest/middleware/admin_static.lua` — отдаёт страницы `admin.html`,
  `admin-bots.html`, `admin-lua.html`, `admin-sql.html` и их JS и CSS только
  администраторам, остальным отвечает 404.

### WebSocket

- Соединение открывается запросом `GET /game/connect`. Число соединений с одного
  адреса ограничено `WS_MAX_CONNECTIONS_PER_IP`, при превышении возвращается
  429 с кодом `ws.too_many_connections`.
- Первым кадром клиент отправляет TEXT — токен сессии ровно из 43 символов.
  game проверяет его у main. При ошибке соединение закрывается с кодом
  `4001 auth_failed`, при сбое базы данных — `1011 internal_error`.
- Повторный вход с тем же токеном закрывает прежнее соединение.
- Если игрок впервые в мире, game создаёт его данные. Гостевой сессии данные
  не создаются.
- Сразу после входа клиент получает сообщение `tick_info` с временем прошлого
  тика, его длительностью и идентификатором мира.
- Дальше идут BINARY-кадры с сообщениями LuaSer. PING отвечает PONG, кадр CLOSE
  или обрыв соединения закрывает соединение с кодом 1000.
- Гость может отправлять только `user_camera` и `default_states`, для остальных
  типов возвращается `ws.guest_forbidden`.

Обработчики лежат в `rest/ws/handlers/messages/<домен>/`, реестр — в
`rest/ws/handlers/handlers.lua`. Модули `rest/ws/modules/` отвечают за приём
сообщений (`handle_message.lua`), реестр клиентов и рассылку (`messages.lua`),
подписки на чанки 64×64 (`chunks.lua`), соединения и лимит по адресу
(`connections.lua`), константы (`constants.lua`).

### Обработчики сообщений

| Домен | Типы сообщений | Назначение |
|---|---|---|
| Игровые данные | `default_states` | Отдаёт клиенту все таблицы баланса из `states/` |
| Игрок | `user_spawn`, `user_camera`, `user_get_data`, `user_tutorial` | Появление в мире, подписка камеры на чанки, данные игрока, обучение |
| Клетки | `grid_cell_buy`, `grid_cell_revolt`, `grid_destroy` | Покупка клетки, восстание, снос |
| Здания | `grid_build_buy`, `grid_build_upgrade`, `grid_build_upgrade_all`, `grid_build_destroy` | Постройка, улучшение, улучшение всех зданий, снос |
| Юниты | `grid_unit_buy`, `grid_unit_move`, `grid_unit_split`, `grid_unit_attack` | Найм, перемещение, разделение отряда, атака |
| Кланы | `clans_info`, `clans_list`, `clans_create`, `clans_join`, `clans_leave`, `clans_kick`, `clans_promote`, `clans_demote`, `clans_bans`, `clans_unban`, `clans_transfer`, `clans_dissolve`, `clans_deposit`, `clans_chat_send`, `clans_settings`, `clans_invite_create`, `clans_invite_list`, `clans_invite_join` | Состав, роли, казна, чат, приглашения, бан-лист, роспуск |
| Почта | `mail_list`, `mail_price`, `mail_send`, `mail_history`, `mail_read`, `mail_search`, `mail_edit`, `mail_delete` | Внутриигровая почта |
| Чат | `chat_send`, `chat_history` | Общий чат мира |
| Рынок | `market_list`, `market_create`, `market_my`, `market_buy`, `market_cancel`, `market_instant_sell` | Ордера игроков и мгновенная продажа |
| Пакты | `pact_create`, `pact_accept`, `pact_decline`, `pact_incoming`, `pact_outgoing`, `pact_active`, `pact_search` | Пакты о ненападении |
| Вассалы | `vassal_list`, `vassal_tax` | Вассалы и налог |
| Квесты | `quests_info`, `quests_claim`, `quests_pixel` | Состояние квестов, получение награды, отметка пиксельной графики |
| ИИ-помощник | `ai_create`, `ai_send`, `ai_cancel`, `ai_settings`, `ai_model` | Диалог с ИИ, настройки, выбор модели |
| Админ | `admin_online`, `admin_kick`, `admin_notify`, `admin_login_as`, `admin_login_code`, `admin_lua_run`, `admin_sql_run`, `admin_scripts_list`, `admin_scripts_get`, `admin_scripts_save`, `admin_scripts_delete` | Инструменты администратора мира |
| ИИ-боты | `admin_bots_meta`, `admin_bots_list`, `admin_bots_create`, `admin_bots_update`, `admin_bots_delete`, `admin_bots_run`, `admin_bots_logs`, `admin_bot_actions` | Управление ИИ-ботами |

Сервер рассылает изменения push-сообщениями без `request_id`: `cell_update`,
`cell_remove`, `cell_attack`, `mail_new`, `mail_edited`, `mail_deleted`,
`quests_update`, `quest_completed`, `ai_done`, `ai_truncated`, а также
`user_get_data` и `tick_info`.

### Сервисы

| Домен | Назначение |
|---|---|
| `services/transaction.lua` | Транзакции через SAVEPOINT |
| `services/grid/` | Карта мира: `cell/`, `build/`, `unit/`, `city/`, `spawn/`, `delay/`, чтение и запись клеток, распад и удаление |
| `services/user/` | Данные игрока, энергия, оплата, отряды, защита новичка; `admin/` — онлайн, кик, коды входа, Lua- и SQL-консоль, скрипты; `is_premium.lua` — эффективный статус с учётом срока |
| `services/premium/` | `active.lua`, `constants.lua` — премиум на срок |
| `services/clans/` | Кланы, содержание кланов (`maintenance/`), прогресс клана (`progress/`) |
| `services/mail/` | Внутриигровая почта: диалоги, системные письма, уведомления об атаках и пактах |
| `services/market/` | Рынок ресурсов |
| `services/pacts/` | Пакты о ненападении |
| `services/vassals/` | Вассалы и налог |
| `services/quests/` | Квесты: ежедневные, выдача, прогресс, состояние |
| `services/chat/` | Общий чат мира |
| `services/liders/` | Ценность игроков и отправка рейтинга в main |
| `services/stats/` | Снимки статистики мира |
| `services/main/` | HTTP-клиент к main, обмен кода на токен, профиль игрока, `server/premium.lua` |
| `services/ai/` | ИИ-помощник: провайдеры, диалоги, лимиты, тарификация, запросы к LLM |
| `services/bots/` | ИИ-боты: хранение, запуск, исполнение действий, контекст, модули поведения |

Читать и менять данные игрока и клетки нужно только через
`services/user/get_key.lua`, `services/user/set_key.lua`,
`services/grid/get_key.lua` и `services/grid/set_key.lua`.

### Таблицы баланса

`states/` — таблицы без логики: здания (`build/`), юниты (`unit/`), ресурсы
(`resource/`), кланы (`clans/`), квесты (`quests/`), веса рейтинга (`liders/`),
нейтральные клетки (`grid/`), настройки ИИ и ботов (`ai/`, `bots/`), премиум
(`ai/premium.lua`). Клиент получает их одним сообщением `default_states`.

### Фоновые задачи

Задачи объявлены в `tasks/tasks.lua`, общий цикл — в `tasks/lib/loop.lua`.
Каждая задача хранит таймер в своём файле и восстанавливает его при старте.

| Задача | Период | Что делает |
|---|---|---|
| `tasks/works/tick.lua` | `TICK_INTERVAL_MINUTES` | Тик мира: добыча ресурсов (+20% для премиума в `factory.lua`), восстановление месторождений, начисление энергии, распад клеток неактивных игроков, удаление нейтральных клеток, запуск ИИ-ботов, рассылка `cell_update`, уведомление «Новый ход» в Telegram для онлайн-игроков |
| `tasks/works/unit_unlocks.lua` | `UNIT_UNLOCK_INTERVAL_SEC` | Снимает истёкшие таймеры отрядов |
| `tasks/works/build_unlocks.lua` | `BUILD_UNLOCK_INTERVAL_SEC` | Завершает строительство и улучшение зданий |
| `tasks/works/stats.lua` | `STATS_INTERVAL_HOURS` | Снимки статистики и отчёты |
| `tasks/works/liders.lua` | `LIDERS_INTERVAL_HOURS` | Считает ценность игроков и отправляет рейтинг в main |
| `tasks/works/pacts.lua` | `PACTS_CLEANUP_INTERVAL_SEC` | Удаляет истёкшие заявки и закончившиеся пакты |
| `tasks/works/clan_maintenance.lua` | `CLAN_MAINTENANCE_INTERVAL_SEC` | Содержание кланов |
| `tasks/works/quests_daily.lua` | `QUESTS_DAILY_INTERVAL_SEC` | Выдаёт ежедневные квесты |

### База данных

- `db/sqlite/sqlite.lua` — обёртка над lsqlite3: PRAGMA из `SQLITE_PRAGMA_*`,
  кеш подготовленных запросов по тексту SQL (`finalize` вызывать не нужно),
  большая транзакция с периодическим коммитом.
- `db/sqlite/utils/migration.lua` — идемпотентные миграции при старте
  (поле `premium_until`).

### Клиент

`client/index.html` — вход в мир, `client/game.html` — игровой клиент,
`client/admin.html`, `client/admin-bots.html`, `client/admin-lua.html`,
`client/admin-sql.html` — админ-панель мира. Скрипты страниц — в
`client/js/pages/`, модули игры (сеть, интерфейс, звук, панели, премиум) — в
`client/js/game/`. Адрес main задаётся константой `MAIN_URL` в
`client/js/pages/index.js` и `client/js/game/websockets.js`: для localhost это
`http://127.0.0.1:8080`, иначе `https://nesworld.ru`. Панель рекламы премиума —
в `client/js/game/premium.js`, стили — `client/css/game/premium.css`.

## Сервис email

Микросервис на Rust (tiny_http, lettre). Слушает `127.0.0.1:9087` и отправляет
письма через `smtp.yandex.ru`, порт 587, STARTTLS.

| Метод | Путь | Описание |
|---|---|---|
| GET | `/` | Проверка запуска |
| GET | `/health` | Проверка живости |
| POST | `/api/send` | Отправка письма: `recipient_email`, `subject`, `message`, необязательное `sender_email` |

Настройки читаются из файла `config.env` в каталоге `email/` — JSON с полями
`email` и `email_password`. Без файла сервис стартует, но каждая отправка
возвращает 500. Адрес сервиса задаётся в main переменной `EMAIL_URL`.

## Сервис telegram

Микросервис на Rust (tiny_http, ureq). Слушает `127.0.0.1:7555`: принимает
сообщения от game и отправляет их через Telegram Bot API, а также опрашивает
бота (`getUpdates`) и отвечает игроку его `chat_id` для профиля.

| Метод | Путь | Описание |
|---|---|---|
| GET | `/` | Проверка запуска |
| GET | `/health` | Проверка живости |
| POST | `/api/send` | Поставить сообщение в очередь: `chat_id`, `text` (1..4096 символов) |

Сервис ничего не знает про игру: тексты уведомлений собирает game
(`game/services/telegram/`). Отправка идёт из очереди с ограничением
`rate_limit_per_sec`, поэтому рассылка не блокирует игру и не упирается в
лимиты Telegram; при переполнении очереди эндпоинт отвечает 429.

Настройки читаются из файла `config.env` в каталоге `telegram/` — JSON с полями
`token` (токен бота), `host`, `port`, `api_base`, `timeout_sec`,
`rate_limit_per_sec`, `queue_capacity`, `poll_updates`, `poll_timeout_sec`,
`max_text_chars`. Без файла сервис не стартует. Адрес сервиса задаётся в game
переменной `TELEGRAM_URL`.

Уведомления game отправляет на события: «Тебя атаковали» (защитник клетки),
«Твой вассал восстал» (лорд), «Новый ход» (онлайн-игроки с `chat_id`),
«Тебя изгнали из клана» (изгнанный). Текст сразу на русском и английском.
Отключаются переменной `TELEGRAM_ENABLED=false`.

## Сервис captcha

Закрытый репозиторий в git-submodule `captcha/`: LuaJIT, lunet и luhtp со своими
`bin/` и `lunet`. Слушает `0.0.0.0:8090`, адрес в коде фиксирован.

- `CAPTCHA_SECRET` — ключ подписи токенов капчи.
- `ADMIN_PASSWORD` — пароль панели мониторинга `/admin`.
- `CAPTCHA_TRUST_PROXY` — доверенные прокси, у которых учитывается
  `X-Forwarded-For`.

main проверяет токены запросами `POST /api/captcha/validate` и
`POST /api/captcha/invalidate` по адресу `CAPTCHA_URL`. Клиент подключает скрипт
виджета `/captcha-client.js` с адреса `CAPTCHA_PUBLIC_URL` и отправляет заголовки
`X-Captcha-Token` и `X-Captcha-Signature`. Если `CAPTCHA_URL` пуст, капча
выключена.

После успешной регистрации адрес становится доверенным на
`CAPTCHA_TRUSTED_TTL_HOURS`: для него капча на входе не запрашивается.
Регистрация, привязка почты и запрос сброса пароля требуют капчу всегда.
Согласие на телеметрию капчи — отдельный флажок в окне согласия; при отказе
используется упрощённая капча без сбора координат и нажатий.

## Сервис sound

Генератор звука для режима съёмки (`docs/studio.md`). Python 3.11+, каталог `sound/`,
полное описание — в [sound/README.md](sound/README.md).

Сервис делает две вещи:

- **эффекты** — процедурный синтез WAV (выстрел, взрыв, захват, фанфары): 20 видов,
  стандартная библиотека, без внешних зависимостей;
- **музыку** — рендер JSON-партитуры движком `sound_source/text2music.py`
  (`numpy`, `scipy`, `lameenc` для MP3).

Команда `mix` собирает **один** аудиофайл на сценарий: все эффекты и музыка
уже смикшены внутри него по таймлайну. `game` запускает один процесс через
`os.execute` и ждёт его завершения.

Два входа:

- CLI `sound/cli.py` — его вызывает `game` через `os.execute`:
  `mix`, `sfx`, `music`, `probe`, `kinds`, `presets`. Результат пишется в `--result` JSON-файл;
- HTTP `sound/server.py` — `GET /health`, `GET /kinds`, `GET /presets`, `POST /sfx`,
  `POST /music`, `GET /files/<имя>`; порт `SOUND_PORT` (8090), токен `SOUND_TOKEN`.

Готовый микс попадает в `game/data/studio_audio/<id сценария>/mix.wav` как временный
файл: манифест лежит в таблице `studio_audio`, браузер забирает его
по `GET /studio/audio/<id>/<файл>` и добавляет в запись видео. Партитуры и промт
для языковой модели — в `sound_source/`.

```
sound/install_deps.sh # зависимости Python (numpy, scipy, lameenc)
sound/up.sh        # install_deps.sh, systemd-юнит, запуск
sound/stop.sh      # остановка и снятие юнита
```

Настройки `game`: `SOUND_ENABLED`, `SOUND_PYTHON`, `SOUND_CLI`, `SOUND_OUTPUT_DIR`,
`SOUND_TIMEOUT_SEC`.

## Сервис бекапов

Два Rust-бинарника в каталоге `backup/`: `backup-service` принимает архивы и
хранит их с ротацией, `backup-agent` забирает бекапы у `game` и `main` и
отправляет в сервис. Полное описание — в [backup/README.md](backup/README.md).

- `game` копирует sqlite постранично (`sqlite3_backup_step`) отдельным
  соединением, поэтому игра не простаивает; готовый снимок лежит в
  `BACKUP_DIR` (`data/backups`), `BACKUP_KEEP` последних файлов.
- Архив для скачивания собирается по запросу: `GET /internal/backup/archive`
  (заголовок `x-internal-token` с `INTERNAL_SECRET`), внутри `game.db`,
  каталог `data` и `meta.json`. Есть также `/internal/backup/status` и
  `/internal/backup/snapshot`.
- `main` собирает бекап только bash-скриптом `main/scripts/backup.sh`:
  `pg_dump -Fc` через `docker exec` в контейнер `BACKUP_PG_CONTAINER` плюс
  каталог `data`, результат — `main/backups/main-<ts>.tar.gz`.
- Агент проверяет `/health` у main и game: если хотя бы один недоступен, бекап
  не выполняется.
- Ротация задаётся в сервисе (`keep`) и в сервисах игры (`BACKUP_KEEP`,
  `BACKUP_ARCHIVE_KEEP`), то есть «сколько максимум файлов одновременно».

```bash
cd backup
cp service/config.env.example service/config.env
cp agent/config.env.example agent/config.env
./up.sh          # сборка, юниты systemd, enable --now
./stop.sh        # остановка и удаление юнитов
```

Юниты: `sworld-backup.service` (хранение) и `sworld-backup-agent.service`
(сбор и отправка). Шаблоны лежат в `backup/deploy/*.service.in`, `up.sh`
подставляет в них путь каталога и пользователя.

## Поток авторизации и входа в мир

1. Игрок регистрируется в main: `POST /auth/register`. Проверяются заголовки
   браузера, капча и возраст (16 лет), действует лимит `REGISTER_LIMIT_PER_DAY`
   регистраций с адреса за сутки.
2. Игрок входит в main: `POST /auth/login` с `identifier` и `password`, получает
   токен сессии и cookie `auth_token`; администратор дополнительно проходит
   проверку `ADMIN_KEY` (мастер-ключ из localStorage `adminMasterKey`), после
   чего сервер выдаёт сессионный `admin_key` в HttpOnly cookie. Капча нужна,
   если адрес ещё не доверенный.
3. Без аккаунта можно войти гостем: `POST /auth/guest` создаёт сессию
   пользователя с id 0. Гость смотрит мир, но не играет.
4. В меню игрок выбирает мир и нажимает «Играть».
5. Клиент вызывает `GET /server/connect` с `Authorization: Bearer <token>`.
   Для премиум-сервера без премиума main возвращает `server.premium_required`.
6. main создаёт одноразовый код в Redis с TTL `SERVER_AUTH_CODE_TTL` и
   возвращает его клиенту.
7. Клиент открывает игровой сервер по адресу `/index.html?code=<code>`.
8. game получает `GET /auth/connect/:code`, main атомарно забирает код из Redis
   и возвращает токен сессии, game запрашивает у main `GET /user/profile` и
   отдаёт клиенту токен и профиль.
9. Клиент сохраняет токен в `localStorage` и открывает `game.html`.
10. Клиент открывает WebSocket `GET /game/connect` и первым кадром отправляет
    токен. game дополнительно проверяет тип премиум-сервера через внутренний
    эндпоинт main с `x-internal-token`; при отсутствии премиума закрывает WS
    кодом `4003 premium_required`.

Код одноразовый: повторный обмен завершится ошибкой. При новом входе старый
токен пользователя удаляется, поэтому активна только одна сессия. Ответы
эндпоинтов и обработчиков — i18n-коды, тексты клиент берёт из
`client/js/i18n/locales/`.

## Привязка почты и сброс пароля

Привязка почты к аккаунту:

1. `POST /user/email/bind` с полем `email` (Bearer, капча). main отправляет
   письмо с цифровым кодом.
2. `POST /user/email/bind/confirm` с полем `code`.
3. `GET /user/email` возвращает привязанный адрес в замаскированном виде.

Сброс пароля:

1. `POST /auth/password/reset/request` с полем `identifier` (капча). main
   отправляет на привязанную почту письмо с кодом.
2. `POST /auth/password/reset/verify` с полями `identifier` и `code`
   возвращает одноразовый `ticket`.
3. `POST /auth/password/reset/confirm` с полями `ticket` и `password`.

Лимиты задаются в `main/deploy/.env`: `EMAIL_BIND_LIMIT_PER_HOUR` запросов
привязки на пользователя в час, `EMAIL_RESET_LIMIT_PER_HOUR` запросов сброса
на адрес в час, `EMAIL_MAX_CODE_ATTEMPTS` попыток ввода кода, срок жизни кода
`EMAIL_CODE_TTL_SECONDS` и тикета `EMAIL_TICKET_TTL_SECONDS`.

## Рейтинг игроков

Задача `liders` сервиса game раз в `LIDERS_INTERVAL_HOURS` часов считает
ценность игроков мира и отправляет её в main запросом
`POST /internal/liders/report` с заголовком `X-Internal-Token`, равным
`INTERNAL_SECRET`, и идентификатором мира `SERVER_ID`. main хранит значения в
таблице `player_servers`. Клиент читает рейтинг через `GET /server/liders`.

`INTERNAL_SECRET` и `SERVER_ID` в `game/deploy/.env` должны совпадать с
секретом main и с id мира в реестре main.

## HTTP API

### main

| Метод | Путь | Доступ | Описание |
|---|---|---|---|
| GET | `/health` | нет | Проверка живости сервиса |
| POST | `/auth/register` | капча, возраст | Регистрация: `username`, `password`, `age_confirmed` |
| POST | `/auth/login` | капча для недоверенных адресов | Вход: `identifier`, `password`; для админа — `admin_key` (мастер-ключ); возвращает `token` и cookie `admin_key` |
| POST | `/auth/guest` | нет | Гостевая сессия: `age_confirmed` |
| POST | `/auth/captcha/status` | нет | Нужна ли капча для адреса |
| POST | `/auth/password/reset/request` | капча | Отправить код сброса: `identifier` |
| POST | `/auth/password/reset/verify` | нет | Проверить код: `identifier`, `code`; возвращает `ticket` |
| POST | `/auth/password/reset/confirm` | нет | Задать пароль: `ticket`, `password` |
| GET | `/server/all` | нет | Список миров |
| GET | `/server/connect` | Bearer | Создать одноразовый код для входа в мир; премиум-сервер без премиума → `server.premium_required` |
| GET | `/server/auth/:code` | нет | Обменять код на токен сессии |
| GET | `/server/liders` | Bearer | Рейтинг мира: `server_id`, `offset`, `limit`, `around_rank` |
| GET | `/user/profile` | Bearer | Профиль текущего пользователя |
| POST | `/user/telegram` | Bearer | Обновить `telegram` и `tg_chat_id` |
| POST | `/user/logout` | Bearer | Завершить сессию |
| GET | `/user/email` | Bearer | Привязанная почта в замаскированном виде |
| POST | `/user/email/bind` | Bearer, капча | Отправить код привязки: `email` |
| POST | `/user/email/bind/confirm` | Bearer | Подтвердить привязку: `code` |
| GET, POST | `/admin/servers` | Bearer, admin (cookie) | Список миров, создание мира |
| PUT, DELETE | `/admin/servers/:id` | Bearer, admin (cookie) | Изменить или удалить мир |
| GET | `/admin/users` | Bearer, admin (cookie) | Список пользователей с фильтрами |
| PUT, DELETE | `/admin/users/:id` | Bearer, admin (cookie) | Изменить флаги или Telegram, удалить пользователя |
| GET, DELETE | `/admin/users/:id/session` | Bearer, admin (cookie) | Активная сессия пользователя, завершение сессии |
| POST | `/internal/liders/report` | `X-Internal-Token` | Приём отчёта рейтинга от game |
| POST | `/internal/server_info` | `X-Internal-Token` | Тип премиум-сервера для game |
| POST | `/consent/cookie` | нет | Запись согласия на cookie |
| POST | `/consent/status` | нет | Текущая версия политики и статус согласия |
| POST | `/consent/accept` | Bearer | Принятие версии политики |

Доступ `admin` означает флаг `is_admin` у пользователя и сессионный `admin_key`
в cookie (HttpOnly, Secure, SameSite=Strict, привязан к user_id/IP/User-Agent).
`GET /admin/users` поддерживает параметры `page`, `limit`, `search`, `sort_by`,
`sort_order`, `is_admin`, `is_premium`.

### game

| Метод | Путь | Доступ | Описание |
|---|---|---|---|
| GET | `/health` | нет | Проверка живости сервиса |
| GET | `/auth/connect/:code` | нет | Обмен кода main на токен и профиль |
| GET | `/auth/profile` | Bearer | Профиль игрока через main |
| GET | `/game/online` | нет | Количество игроков онлайн |
| GET | `/game/connect` | WebSocket | Игровое соединение; премиум-сервер без премиума → 4003 |

## WebSocket-протокол

- Запрос: таблица `{ type, request_id, ... }`, закодированная LuaSer в
  BINARY-кадре. Ответ: `{ request_id, type, data }` или
  `{ request_id, type, error }`, где `error` — i18n-код.
- Сообщения без `request_id` — события сервера (push).
- Лимит входящего сообщения — 8192 байт, для администратора — 131072 байт.
  Превышение возвращает `ws.message_too_large`.
- Неизвестный `type` возвращает `ws.handler_not_found`, исключение в
  обработчике — `ws.handler_error`.
- Коды закрытия: `1000` — штатно, `4001` — ошибка аутентификации,
  `4003` — премиум-сервер без премиума, `1011` — внутренняя ошибка.

## Данные и Redis

### PostgreSQL (main)

Таблица `users`:

- `id`, `username`, `password_hash`, `salt`
- `telegram`, `email`, `tg_chat_id`
- `is_premium`, `premium_until` (индекс), `is_admin`
- `consent_*` (версия, дата, флаги cookie/капча-телеметрии)
- `last_login`, `created_at`

Таблица `servers`:

- `id`, `mode` (`local` или `public`), `name`, `domain`
- `host`, `port`, `max_players`, `is_premium`
- `created_at`

Таблица `player_servers` — ценность игрока на мире для рейтинга:

- `player_id`, `server_id`
- `value`, `captured_territories`
- `updated_at`

Таблица `consents` — фиксация согласий (пользователь, версия, дата, флаги).

Миграции идемпотентны и выполняются автоматически при успешном подключении main
к PostgreSQL.

### SQLite (game)

База мира лежит в файле `SQLITE_DB_PATH`, по умолчанию `data/game.db`.
Миграции выполняются при старте game.

- Игроки и карта: `users`, `cells`, `cities`, `spawn_places`
- Взаимодействия: `vassal_taxes`, `pact_requests`
- Кланы: `clans`, `clan_members`, `clan_quests`, `clan_bans`, `clan_invites`
- Почта и чат: `conversations`, `conversation_members`, `messages`,
  `chat_messages`
- Рынок: `market_lots`
- Квесты: `user_quest_state`, `user_quests`, `user_quests_used`,
  `user_quests_once`
- Статистика: `user_stats`
- ИИ-помощник: `ai_conversations`, `ai_usage`, `ai_usage_ip`
- ИИ-боты: `bots`, `bot_logs`, `bot_state`
- Премиум: поле `premium_until` в `users`

### Ключи Redis (main)

- `session:user:<user_id>` — текущий токен пользователя.
- `session:token:<token>:user_id` — обратный индекс токена.
- `server:auth:code:<code>` — одноразовый код перехода в мир.
- `servers:list` — кэш списка миров на 60 секунд.
- `captcha:trusted:<ip>` — доверенный адрес капчи.
- `register:limit:<ip>`, `guest:limit:<ip>` — лимиты регистраций и гостевых
  сессий по адресу.
- `email:limit:<область>:<адрес или id>`, `email:attempt:<область>:<id>`,
  `email:code:<область>:<id>` — лимиты, попытки и коды из писем.
- `email:ticket:<ticket>` — тикет сброса пароля.

Префиксы сессий настраиваются через `SESSION_KEY_PREFIX_USER` и
`SESSION_KEY_PREFIX_TOKEN`.

## Конфигурация

Каждый сервис читает `.env` из своей папки `deploy/`. Файл загружается в
`main.lua` через `require("libs.env")` и `doenv("deploy/.env")`, после чего
значения читаются через `libs/config`. Запускать сервис нужно из корня его
каталога, иначе `.env` не найдётся. Новый ключ добавляется сразу в код и в
`deploy/.env.example`.

```bash
cp main/deploy/.env.example main/deploy/.env
cp game/deploy/.env.example game/deploy/.env
```

### main

| Переменная | Назначение |
|---|---|
| `HTTP_HOST`, `HTTP_PORT` | Адрес и порт HTTP-сервера |
| `HTTP_CORS` | Включить CORS для локальной разработки |
| `RELEASE_CLIENT` | Раздавать статику из `client/release` |
| `POSTGRES_HOST`, `POSTGRES_PORT` | Адрес PostgreSQL |
| `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD` | База и учётные данные |
| `POSTGRES_SSLMODE` | Режим SSL PostgreSQL |
| `POSTGRES_CONNECT_TIMEOUT` | Таймаут подключения, секунды |
| `POSTGRES_MAX_CONNS` | Размер пула соединений |
| `REDIS_HOST`, `REDIS_PORT` | Адрес Redis |
| `REDIS_TIMEOUT_MS` | Таймаут Redis, миллисекунды |
| `SESSION_TTL` | Время жизни сессии, секунды |
| `GUEST_LIMIT_PER_HOUR` | Гостевых сессий с одного адреса в час |
| `REGISTER_LIMIT_PER_DAY` | Регистраций с одного адреса в сутки |
| `SESSION_KEY_PREFIX_USER` | Префикс ключа пользователя |
| `SESSION_KEY_PREFIX_TOKEN` | Префикс ключа токена |
| `SERVER_AUTH_CODE_TTL` | Время жизни кода перехода в мир, секунды |
| `ADMIN_KEY` | Мастер-ключ входа администратора (localStorage `adminMasterKey`) |
| `INTERNAL_SECRET` | Секрет приёма отчётов рейтинга и `server_info` от game |
| `CAPTCHA_URL` | Адрес капчи для проверки токенов; пусто — капча выключена |
| `CAPTCHA_PUBLIC_URL` | Адрес капчи для клиентского скрипта |
| `CAPTCHA_TIMEOUT_MS` | Таймаут запроса к капче |
| `CAPTCHA_TRUSTED_TTL_HOURS` | Срок доверия адреса после регистрации, часы |
| `EMAIL_URL` | Адрес сервиса email |
| `EMAIL_TIMEOUT_MS` | Таймаут запроса к сервису email |
| `EMAIL_CODE_TTL_SECONDS` | Время жизни кода из письма, секунды |
| `EMAIL_MAX_CODE_ATTEMPTS` | Попыток ввода кода |
| `EMAIL_BIND_LIMIT_PER_HOUR` | Запросов привязки почты на пользователя в час |
| `EMAIL_RESET_LIMIT_PER_HOUR` | Запросов сброса пароля на адрес в час |
| `EMAIL_TICKET_TTL_SECONDS` | Время жизни тикета сброса пароля, секунды |
| `CLEANUP_INTERVAL` | Период очистки неактивных аккаунтов, секунды |
| `CLEANUP_BATCH_SIZE` | Размер порции очистки |
| `CLEANUP_INACTIVE_DAYS` | Через сколько дней без входа удалять аккаунт |
| `CONTAINER_MEMORY_LIMIT`, `CONTAINER_CPU_LIMIT` | Лимиты PostgreSQL в docker-compose |

### game

| Переменная | Назначение |
|---|---|
| `HTTP_HOST`, `HTTP_PORT` | Адрес и порт игрового HTTP-сервера |
| `HTTP_CORS` | Включить CORS для локальной разработки |
| `RELEASE_CLIENT` | Раздавать статику из `client/release` |
| `MAIN_SERVER_PROTOCOL` | `http` или `https` |
| `MAIN_SERVER_HOST`, `MAIN_SERVER_PORT` | Адрес сервиса main |
| `MAIN_SERVER_TIMEOUT_MS` | Таймаут запросов к main |
| `SQLITE_SAVE_TIME` | Период коммита транзакции, секунды |
| `SQLITE_DB_PATH` | Путь к базе мира |
| `SQLITE_PRAGMA_JOURNAL_MODE`, `SQLITE_PRAGMA_SYNCHRONOUS`, `SQLITE_PRAGMA_CACHE_SIZE`, `SQLITE_PRAGMA_TEMP_STORE`, `SQLITE_PRAGMA_BUSY_TIMEOUT`, `SQLITE_PRAGMA_MMAP_SIZE`, `SQLITE_PRAGMA_FOREIGN_KEYS`, `SQLITE_PRAGMA_AUTO_VACUUM` | Настройки SQLite |
| `SQLITE_PRAGMA_OPTIMIZE` | Выполнять `PRAGMA optimize` при закрытии базы |
| `WS_MAX_CONNECTIONS_PER_IP` | Лимит WebSocket-соединений с одного адреса |
| `TICK_INTERVAL_MINUTES` | Период тика мира и таймера хода, минуты (дефолт 3) |
| `MOVE_DELAY_HOURS` | Кулдаун удаления клетки, часы |
| `SPAWN_DISTANCE` | Расстояние от чужих клеток для появления игрока |
| `USER_INACTIVITY_DAYS`, `USER_INACTIVITY_RATE_PERCENT` | Распад клеток неактивных игроков |
| `NEUTRAL_REMOVE_RATE_PERCENT` | Удаление нейтральных клеток |
| `ADMIN_LOGIN_CODE_TTL` | Время жизни кода входа от имени игрока, секунды |
| `UNIT_UNLOCK_INTERVAL_SEC`, `UNIT_UNLOCK_STATE_PATH` | Задача таймеров отрядов |
| `BUILD_UNLOCK_INTERVAL_SEC`, `BUILD_UNLOCK_STATE_PATH` | Задача таймеров зданий |
| `TICK_STATE_PATH` | Файл таймера тика |
| `PACTS_CLEANUP_INTERVAL_SEC`, `PACTS_CLEANUP_STATE_PATH` | Задача очистки пактов |
| `MAIL_RETENTION_DAYS` | Срок жизни писем, дни |
| `MAIL_COST_PER_CELL`, `MAIL_MIN_PRICE` | Цена письма за клетку дистанции и минимальная цена |
| `MAIL_SEND_COOLDOWN` | Пауза между отправками писем, секунды |
| `STATS_INTERVAL_HOURS`, `STATS_STATE_PATH` | Задача снимков статистики |
| `CHAT_SEND_COOLDOWN` | Пауза между сообщениями чата, секунды |
| `CHAT_RETENTION_HOURS` | Срок жизни сообщений чата, часы |
| `SERVER_ID` | Идентификатор мира в реестре main |
| `INTERNAL_SECRET` | Токен для отчётов рейтинга и `server_info` в main |
| `LIDERS_INTERVAL_HOURS`, `LIDERS_STATE_PATH` | Задача рейтинга |
| `CLAN_MAINTENANCE_INTERVAL_SEC`, `CLAN_MAINTENANCE_STATE_PATH` | Задача содержания кланов |
| `CLAN_MAINTENANCE_RATE_PERCENT` | Ставка содержания клана |
| `QUESTS_DAILY_INTERVAL_SEC`, `QUESTS_DAILY_STATE_PATH` | Задача ежедневных квестов |
| `AI_PROVIDERS` | Список провайдеров LLM через запятую; пусто — ИИ отключён |
| `AI_PROVIDER_<ИМЯ>_URL`, `AI_PROVIDER_<ИМЯ>_KEY` | Адрес и ключ провайдера |
| `AI_PROVIDER_<ИМЯ>_PARSER` | Формат ответа: `openai` или `anthropic` |
| `AI_PROVIDER_<ИМЯ>_MAX_TOKENS`, `AI_PROVIDER_<ИМЯ>_BODY_EXTRA` | Лимит токенов и дополнительные поля запроса |
| `AI_REQUEST_TIMEOUT` | Таймаут запроса к LLM |
| `AI_MAX_CONCURRENT`, `AI_QUEUE_TIMEOUT` | Лимит одновременных запросов и ожидание в очереди |
| `BOTS_MAX` | Максимальное число ботов |
| `BOTS_ID_BASE` | Начальный идентификатор бота |
| `BOTS_RADIUS` | Радиус обзора бота в клетках |
| `BOTS_MAX_CELLS`, `BOTS_MAX_PLAYERS`, `BOTS_MAX_CLANS` | Сколько клеток, игроков и кланов попадает в контекст бота |
| `BOTS_MAX_ACTIONS` | Максимум действий бота за тик |
| `BOTS_TICK_BUDGET` | Бюджет времени на тик ботов, секунды |
| `BOTS_RESUME_DELAY` | Задержка возобновления прерванного бота, секунды |
| `TELEGRAM_ENABLED` | Включить уведомления в Telegram |
| `TELEGRAM_URL` | Адрес сервиса telegram |
| `TELEGRAM_TIMEOUT_MS` | Таймаут запроса к сервису telegram |
| `TELEGRAM_TURN_DELAY_MS` | Пауза между сообщениями рассылки «Новый ход» |
| `SOUND_ENABLED` | Разрешить сборку звуков режима съёмки |
| `SOUND_PYTHON`, `SOUND_CLI` | Интерпретатор и путь к `sound/cli.py` |
| `SOUND_OUTPUT_DIR` | Каталог временных файлов звука |
| `SOUND_TIMEOUT_SEC` | Таймаут сборки микса, секунды |

Сроки хранения (журналы, письма, чат, неактивные аккаунты) — в
`main/config/retention.lua` и `game/config/retention.lua`; те же числа попадают
в документы, фоновые задачи и сервисы.

В `game/deploy/.env.example` приведён провайдер `wellflow`: для него ключи
записываются как `AI_PROVIDER_WELLFLOW_URL`, `AI_PROVIDER_WELLFLOW_KEY` и
`AI_PROVIDER_WELLFLOW_PARSER`.

Файлы `.env` с реальными секретами нельзя коммитить. В репозитории должны
оставаться только безопасные значения в `.env.example`.

## Требования

- Linux x86_64: `lunet` и нативные модули `.so` собраны под Linux. На Windows
  сервисы запускаются через WSL.
- `lunet` — бинарник со встроенным LuaJIT-рантаймом. Должен лежать в каталоге
  сервиса и запускаться как `./lunet main.lua`.
- Нативные модули в `main/bin/` и `game/bin/`:
  - `cjson.so`, `httpc.so`, `ws_frame.so`, `ws_tools.so`;
  - `redis.so` и `libscram_pbkdf2.so` — только для main;
  - `lsqlite3.so` — только для game.
- PostgreSQL 16 (можно поднять из `main/deploy/docker-compose.yml`).
- Redis 6 или 7.
- Системная библиотека `libhiredis-dev` — требуется модулю `redis.so`.
- Node.js — для тестового стенда и сборки клиента.
- Docker — для PostgreSQL и для тестового стенда.
- Rust — для сборки сервисов email и telegram.
- Python 3.11+ — для сервиса sound: эффекты работают на стандартной библиотеке,
  музыка требует `sound/requirements.txt` (`numpy`, `scipy`, `lameenc`).
- `coreutils` (`timeout`, `mkdir`, `rm`) — для запуска генератора звука из game.
- Доступ к репозиторию `captcha`: submodule подключается по SSH.
- Для сборки окружения при необходимости:
  `build-essential`, `cmake`, `libluajit-5.1-dev`, `libuv1-dev`.

Проверка, что бинарники на месте:

```bash
ls -la main/lunet main/bin game/lunet game/bin
```

## Развёртывание

### 1. Клонирование

```bash
git clone --recurse-submodules https://github.com/Max-Dil/sWorld9.git sWorld9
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

Миграции выполняются автоматически при старте main и game. Отдельного шага
`migrate` нет.

### 4. Настройка окружения

```bash
cp main/deploy/.env.example main/deploy/.env
cp game/deploy/.env.example game/deploy/.env
```

Обязательно замените:

- `POSTGRES_PASSWORD` на длинный случайный пароль;
- `ADMIN_KEY` и `INTERNAL_SECRET` в main на длинные случайные значения;
- `INTERNAL_SECRET` в game на то же значение, что и в main;
- адреса и порты, если БД и Redis находятся на других хостах;
- `MAIN_SERVER_HOST` и `MAIN_SERVER_PORT` в game, если main запущен не на
  `127.0.0.1:8080`.

### 5. Сервис captcha

Из каталога `captcha`:

```bash
cp .env.example .env
# задайте CAPTCHA_SECRET и ADMIN_PASSWORD
./lunet main.lua
```

Адрес капчи в `main/deploy/.env` — `CAPTCHA_URL` и `CAPTCHA_PUBLIC_URL`, по
умолчанию `http://127.0.0.1:8090`.

### 6. Сервис email

В каталоге `email/` создайте `config.env`:

```json
{"email": "user@yandex.ru", "email_password": "пароль приложения"}
```

Сборка и запуск:

```bash
cd email
cargo build --release
./target/release/email-service
```

Сервис слушает `127.0.0.1:9087`, это значение `EMAIL_URL` по умолчанию.
Без сервиса email привязка почты и сброс пароля отвечают `email.not_configured`.

### 7. Сервис telegram

В каталоге `telegram/` создайте `config.env`:

```json
{"host": "127.0.0.1", "port": 7555, "token": "<токен бота>", "poll_updates": true}
```

Остальные поля необязательны, значения по умолчанию — в
`telegram/config.env.example`. Сборка и запуск:

```bash
cd telegram
cargo build --release
./target/release/telegram-service
```

Сервис слушает `127.0.0.1:7555`, это значение `TELEGRAM_URL` по умолчанию.
Игрок пишет боту `/start`, получает `chat_id` и вводит его в профиле.
Без сервиса уведомления не отправляются, а игра пишет ошибку в лог.

### 8. Первый администратор

Отдельной команды создания администратора нет. После регистрации первого
пользователя выдайте ему флаг вручную:

```bash
docker exec -it sworld_db psql -U sworld_admin -d sworld \
  -c "UPDATE users SET is_admin = TRUE WHERE username = 'your_username';"
```

После этого пользователь сможет войти в `admin.html`. Для входа ему нужно
каждый раз вводить мастер-ключ `ADMIN_KEY` (сохраняется в localStorage
`adminMasterKey`); сессионный `admin_key` сервер выдаёт в HttpOnly cookie.

### 9. Запуск сервисов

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
curl http://127.0.0.1:9087/health
```

Ожидаемый ответ main и game: `{"status":"ok"}`.

### 9. Добавление игрового мира

1. Откройте `http://127.0.0.1:8080/admin.html`.
2. Войдите под администратором, введя мастер-ключ `ADMIN_KEY`.
3. Создайте сервер с типом `local`:
   - `name` — произвольное имя мира;
   - `host` — адрес, доступный из браузера (например, `127.0.0.1`);
   - `port` — порт game (например, `8081`);
   - `max_players` — лимит игроков;
   - `is_premium` — закрыть вход игрокам без премиума.
4. Для типа `public` дополнительно нужен домен. Он используется для HTTPS и
   проверки `/health` из меню.
5. Пропишите id созданного мира в `game/deploy/.env` переменной `SERVER_ID`.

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

## Тестирование

Основной способ проверки кода — модуль `tests/`. Он сам поднимает изолированный
стенд: контейнеры PostgreSQL и Redis, стабы captcha, email и telegram, сервисы
main и game на тестовых портах, затем прогоняет сценарии через `node --test` и
останавливает стенд.

```text
tests/
├── run.js                 точка входа: стенд, сценарии, остановка стенда
├── scenarios/*.test.js    сценарии, обнаруживаются автоматически (24 шт.)
├── lib/                   ассерты, фикстуры, HTTP и WS-клиенты, LuaSer, доступ к PostgreSQL
├── infra/                 окружение, compose, процессы, стабы, очистка
├── deploy/                docker-compose.test.yml и docker.test.env
└── tmp/                   временные файлы стенда, не в git
```

Что нужно:

- Команды вводятся из корня репозитория. На Windows — из PowerShell: сам
  раннер запускает `lunet` и `docker compose` через `wsl.exe`, поэтому в WSL
  должны быть видны репозиторий и Docker.
- Docker должен быть запущен. В WSL нужна утилита `fuser` (пакет `psmisc`).
- Если `tests/node_modules` отсутствует, сначала выполните `npm install` в
  папке `tests`.
- Файл `tests/deploy/docker.test.env` входит в git и содержит только тестовые
  значения; при необходимости его можно переопределить локально, но правки не
  должны попадать в коммит. Содержимое:

```ini
TEST_POSTGRES_PORT=15432
TEST_REDIS_PORT=16379
TEST_MAIN_HTTP_PORT=18080
TEST_GAME_HTTP_PORT=18081
TEST_CAPTCHA_STUB_PORT=18090
TEST_EMAIL_STUB_PORT=19087
TEST_POSTGRES_DB=sworld_test
TEST_POSTGRES_USER=sworld_test
TEST_POSTGRES_PASSWORD=sworld_test_password
TEST_INTERNAL_SECRET=sworld_test_internal_secret
TEST_ADMIN_KEY=sworld_test_admin_key
```

Команды:

```bash
# список сценариев
node tests/run.js --list

# группы сценариев
node tests/run.js --groups

# все сценарии: синтаксис tests, БД, стабы, main, game, сценарии, остановка стенда
node tests/run.js

# выбранные сценарии
node tests/run.js auth grid

# затронутые группы по изменённым файлам (без запуска стенда)
node tests/run.js --changed --plan

# оставить стенд запущенным после прогона для ручной проверки
node tests/run.js --keep
```

На время прогона `main/deploy/.env` и `game/deploy/.env` подменяются
тестовыми, база игры лежит в `tests/tmp/game/`, после прогона файлы
восстанавливаются. Каждый сценарий печатает PASS или FAIL, при ошибке
выводятся последние 30 строк логов сервисов. Прогон пройден, когда выполнено
`N == M` в строке `Итого: N/M прошло`.

Сценарии выполняются строго последовательно, параллельные прогоны запрещены.
ИИ-помощник, ИИ-боты и сервис captcha сценариями не покрываются, captcha и
email заменены стабами. Состояние игры в тестах готовится через админ-канал
(`admin_sql_run`, `admin_lua_run`), а не правкой файла базы.

В `tests/lib/http.js` используется единый User-Agent: сессионный админ-ключ
привязан к отпечатку UA. Новые пути сервисов и миграций добавлены в
`tests/groups.js` (включая `globalAreas` для миграций и `.env`).

## Непрерывная интеграция

Workflow `.github/workflows/tests.yml` запускает полный прогон `node tests/run.js`
на `ubuntu-24.04` при push в `develop` и `main`, на pull request и вручную
(`workflow_dispatch`). Параллельные прогоны одной ветки отменяются.

Шаги: установка библиотек рантайма (`libuv1t64`, `libcurl4t64`,
`libhiredis1.1.0`, `libluajit-5.1-2`, `libpq5`, `libsqlite3-0`, `psmisc`,
`luajit`), проверка `ldd` для `lunet` и всех `bin/*.so`, `npm ci` в `tests/`,
синтаксис Lua через `luajit -bl`, выбор сценариев (`--plan`), полный прогон.
Логи стенда (`tests/tmp/logs`, `main/logs`, `game/logs`) выгружаются артефактом
`test-logs` независимо от результата.

`lunet` и нативные модули `bin/*.so` лежат в git как бинарники (ELF x86_64),
поэтому раннеру не нужны сборочные инструменты и секреты. Сабмодуль `captcha`
в CI не выкачивается: он подключается по SSH и тестами не используется, вместо
него работает стаб.

## Запуск нескольких игровых серверов

Каждый экземпляр game — отдельный каталог с собственной копией `lunet`, `bin/`,
`client/`, `deploy/.env` и `data/`. Имена миров и адреса хранятся в main, поэтому
экземпляры не знают друг о друге.

```bash
cp -a game game-2
cd game-2
# измените HTTP_PORT, например на 8082
# пропишите SERVER_ID — id нового мира в реестре main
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

HTTP-серверы luhtp не завершают TLS. Для публичного доступа ставьте Nginx или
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

- заголовок `X-Real-IP` обязателен: по нему считаются лимиты регистраций,
  гостевых сессий и WebSocket-соединений и доверие капчи;
- WebSocket мира (`/game/connect`) работает через заголовки `Upgrade` и
  `Connection` из примера;
- в админке main укажите мир с `mode=public` и нужным `domain`;
- `privacy.html` и `term.html` отдаются из `main/client/` как обычная статика;
- в `HTTP_CORS` для production лучше поставить `false`, а CORS настроить на
  прокси;
- для HTTPS используйте `certbot` или другой менеджер сертификатов;
- сервисы email, telegram и captcha наружу не публикуйте.

## Логи и диагностика

Каждый Lua-сервис (main и game) пишет в свой каталог `logs/`:

- `access.log` — HTTP-запросы;
- `info.log` — успешные операции и события;
- `warning.log` — некорректные запросы и отказы доступа;
- `error.log` — ошибки БД, Redis, HTTP и внутренние исключения.

При достижении 5 МБ файл переименовывается в `*.bak.log`, а запись начинается
заново. Сроки хранения журналов — в `config/retention.lua`, очистка —
`main/tasks/workers/cleanup_logs.lua` и `game/services/chat/cleanup.lua`.

Типовые проблемы:

| Симптом | Причина и решение |
|---|---|
| `Error open file: deploy/.env` | Сервис запущен не из своего корня |
| `module 'redis' not found` | Нет `bin/redis.so` или не установлен `libhiredis-dev` |
| `module 'lsqlite3' not found` | Нет `game/bin/lsqlite3.so` |
| `postgres: not connected` | Неверные `POSTGRES_*`, БД не запущена |
| `Error create postgres pool` | Проверьте хост, порт, пароль и `pg_hba.conf` |
| `redis: not connected` | Redis не запущен или неверные `REDIS_*` |
| `500` при регистрации | Смотрите `logs/error.log` и миграции |
| `403` с `captcha.required` или `captcha.invalid` | Клиент не прошёл капчу или токен капчи устарел |
| `503` с `captcha.unavailable` | Сервис капчи недоступен, проверьте `CAPTCHA_URL` |
| `email.not_configured` | Не задан `EMAIL_URL` в main |
| `email.send_failed` | Сервис email не отправил письмо: смотрите его вывод и `config.env` |
| `telegram.not_configured` | Не задан `TELEGRAM_URL` в game |
| `telegram.send_failed` | Сервис telegram недоступен: смотрите его вывод, токен бота и `TELEGRAM_URL` |
| `401` при входе администратора | Не передан или неверен мастер-ключ `ADMIN_KEY` |
| `401 admin.key_required`, `403 admin.key_invalid` | Запрос к `/admin` без сессионного `admin_key` в cookie или с неверным ключом |
| `admin.html` отвечает 404 | Пользователь не администратор, админ-статика скрыта |
| `401` при `/server/connect` | Токен отсутствует, истёк или заменён новым входом |
| `429` при `/game/connect` | Превышен `WS_MAX_CONNECTIONS_PER_IP`; за прокси проверьте передачу `X-Real-IP` |
| `4003 premium_required` | Премиум-сервер, у игрока нет активного премиума |
| WebSocket закрывается с `4001` | main не подтвердил токен: истёк, заменён новым входом или main недоступен |
| `main.unavailable` в игре | main недоступен, проверьте `MAIN_SERVER_*` в game |
| Рейтинг не обновляется | `INTERNAL_SECRET` в main и game различается или `SERVER_ID` не совпадает с id мира |
| Клиент игры обращается не к тому main | Проверьте `MAIN_URL` в `game/client/js/pages/index.js` и `game/client/js/game/websockets.js` |
| Порты тестового стенда заняты | Идёт другой прогон `tests/` или стенд оставлен с `--keep` |
| `legal: реквизиты не заполнены` | Проверьте `main/config/legal.lua` (ИНН 12 цифр, e-mail с доменом) |

## Разработка

- [AGENTS.md](AGENTS.md) — обязательные правила: структура HTTP-эндпоинтов,
  роутеров, WebSocket-обработчиков и сервисов, логирование, экономия GC, стиль
  Lua и JavaScript, регламент тестирования и коммитов.
- [docs/](docs/README.md) — документация для разработчиков: архитектура,
  сервисы, WebSocket, базы данных, конфигурация, конвенции, справочник luhtp,
  звуковое сопровождение.
- [.agents/](.agents/README.md) — роли ИИ-агентов и порядок их работы.
- [GAME.md](GAME.md) — игровой дизайн и баланс.

Ключевые правила:

- `luhtp` не изменяется.
- HTTP-эндпоинты и WebSocket-обработчики не обращаются к базе данных напрямую,
  только через сервисы.
- Комментарии в коде запрещены. Первая строка файла — его полный путь, в конце
  файла нет пустой строки.
- Коммиты делаются только по указанию владельца проекта, изменения
  отправляются в `origin/develop`.

Быстрая проверка синтаксиса без стенда (PowerShell, из корня репозитория):

```powershell
$bad = 0; Get-ChildItem game, main -Recurse -Filter *.lua | Where-Object { $_.FullName -notmatch '[\\/]luhtp[\\/]' } | ForEach-Object { luajit -bl $_.FullName | Out-Null; if ($LASTEXITCODE -ne 0) { Write-Host "ERROR: $($_.FullName)"; $bad++ } }; Get-ChildItem game/client/js, main/client/js -Recurse -Filter *.js | ForEach-Object { node --check $_.FullName; if ($LASTEXITCODE -ne 0) { Write-Host "ERROR: $($_.FullName)"; $bad++ } }; if ($bad -eq 0) { 'SYNTAX_OK' } else { "SYNTAX_FAIL: $bad" }
```

Сборка клиента — минификация HTML, CSS и JS в `client/release/`, скрипту нужен
`node`:

```bash
cd main/client && ./build.sh
cd game/client && ./build.sh
```

Чтобы сервис раздавал сборку вместо исходников, установите `RELEASE_CLIENT=true`.

Юридические страницы собираются из `main/config/legal/*.txt` генератором
`main/tools/legal/render.lua` (из папки `main`):

```bash
luajit tools/legal/render.lua
luajit tools/legal/render.lua --check
```

## Текущее состояние

Реализовано:

- регистрация, вход, гостевой вход, выход и сброс пароля по почте;
- возрастная проверка 16 лет при регистрации и гостевом входе;
- сессии в Redis, одна активная сессия на пользователя;
- капча, привязка почты, письма с кодами, согласие на телеметрию капчи;
- реестр миров, одноразовые коды входа, рейтинг игроков;
- админ-панель main: сессионный `admin_key` в HttpOnly cookie, мастер-ключ
  `ADMIN_KEY` только для входа, привязка к user_id/IP/User-Agent;
- юридический блок 152-ФЗ: `privacy.html` и `term.html` из генератора,
  `robots.txt`, `sitemap.xml`, ссылки в подвалах и меню, окно повторного
  согласия при смене версии политики;
- игровой мир: клетки, здания, юниты, города, вассалы и налог, восстание, пакты;
- кланы, внутриигровая почта, чат, рынок, квесты, обучение;
- премиум на срок (1–24 месяца): выдача в админке, `premium_until`, фоновый
  worker, гейт премиум-серверов в main и game, WS-код `4003`;
- бонусы премиума: +20% добычи в `factory.lua`, увеличенные лимиты ИИ,
  панель рекламы с тремя бонусами (RU/EN), гостям не показывается;
- WebSocket-протокол на LuaSer с push-обновлениями карты;
- ИИ-помощник и ИИ-боты;
- админ-панель мира: онлайн, кик, рассылка, вход от имени игрока, Lua- и
  SQL-консоль, скрипты, боты;
- фоновые задачи мира, очистка неактивных аккаунтов и журналов по retention;
- стенд интеграционных тестов `tests/`: 20 сценариев, 225 тестов;
- клиент с локализацией ru и en, звуком и минифицированной сборкой.

Ограничения:

- ИИ-помощник, ИИ-боты и сервис captcha не покрыты интеграционными тестами;
- миграции не версионированы: схема создаётся идемпотентными
  `CREATE ... IF NOT EXISTS` при старте;
- HTTP-серверы не завершают TLS, нужен reverse proxy;
- первый администратор назначается SQL-запросом.

Игровой дизайн подробно описан в [GAME.md](GAME.md), порядок работы с
кодовой базой — в [AGENTS.md](AGENTS.md), роли агентов — в
[.agents/README.md](.agents/README.md).