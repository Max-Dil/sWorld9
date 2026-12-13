# tests.md — отчёт о покрытии тестами и инструкция по доработке

Отчёт составлен по фактическому состоянию репозитория: сверены все файлы
`game/services/**`, `main/services/**`, `game/rest/**`, `main/rest/**` со
сценариями в `tests/scenarios/*.test.js` и инфраструктурой `tests/infra`.

Состояние на 04.12.2026: 19 сценариев, 205 тестов, 11 групп плюс
псевдогруппа `all`; полный прогон `node tests/run.js` с чистого стенда —
`Итого: 19/19 прошло`.

---

## 1. Назначение

Документ для модели, которая будет расширять интеграционные тесты. Здесь:

- как устроен тестовый стенд и какие правила соблюдать;
- что уже покрыто и в каких файлах;
- что осталось за пределами стенда и почему;
- дефекты, найденные тестами;
- регламент работы.

## 2. Исключено из тестирования (не тратить время)

По решению владельца проекта — **не нужно тестировать**:

- `game/services/ai/**` и WS-обработчики `rest/ws/handlers/messages/ai/*`
  (ИИ-чаты) — это внешний LLM-сервис;
- `game/services/bots/**` и WS-обработчики `rest/ws/handlers/messages/admin/bots_*`,
  `admin/bot_actions` (ИИ-боты) — внешний сервис;
- сервис `captcha/` — закрытый внешний репозиторий, в тестах заменяется стабом;
- сервис `email/` (Rust, tiny_http) — в тестах заменяется стабом
  (`tests/infra/stubs_worker.js`), сам микросервис отдельно не проверяем;
- сервис `telegram/` (Rust, tiny_http) — в тестах заменяется стабом, сценарий
  `telegram` проверяет, что game шлёт правильные сообщения; сам Bot API и
  сервис отдельно не проверяем.

Всё остальное покрыто сценарием хотя бы на happy path и основные ошибки
валидации.

## 3. Как устроен тестовый стенд

- Точка входа: `node tests/run.js` из корня репозитория (на Windows сервисы
  и docker запускаются через WSL). Ключи: `--list` — сценарии, `--groups` —
  группы, `--group <имя>` (или `-g`) — запустить группу, `--changed` — группы
  по изменённым файлам из `git status`, `--plan` — показать выбор без запуска
  стенда, `--fail-fast` — остановиться на первом FAIL, `--keep` — оставить
  стенд после прогона. Имена сценариев через пробел — запустить только их.
- Порядок прогона: `node --check` всех js → проверка свободных портов →
  генерация tmp-окружения и подмена `.env` (`tests/infra/env.js`) →
  docker postgres + redis (`tests/infra/compose.js`, база создаётся с нуля) →
  стабы captcha/email/telegram → запуск сервисов main и game → сценарии строго
  последовательно (`node --test`, таймаут 180 с на сценарий) → teardown и
  восстановление `.env`.
- Сценарии обнаруживаются автоматически: любой файл
  `tests/scenarios/*.test.js`, порядок — по алфавиту. Новый файл писать по
  образцу существующих: первая строка — путь к файлу, в конце файла нет
  пустой строки, без комментариев в логике.
- Ассерты (`tests/lib/assert.js`): `assertStatus`, `assertCode` (i18n-код),
  `assertWsError`, `assertEqual`, `assertOk`, `assertHasField`.
  Все ответы бэкенда — i18n-коды ошибок, сверяй их с кодами из сервисов.

### 3.1 Группы сценариев

Группы описаны в `tests/groups.js`: имя, заголовок, список сценариев и префиксы
путей, правки в которых эту группу требуют. На итерациях запускается только
нужная группа, полный прогон — перед передачей работы и перед коммитом.

`--changed` берёт изменённые файлы из `git status`, выбирает группу по самому
длинному совпавшему префиксу пути и печатает решение. Если путь не сопоставлен
(новый каталог, правка `tests/run.js`), запускаются все сценарии — защита от
пропуска. Документация, `.agents/`, `captcha/`, `email/`, `sound_source/` и
`tests/tmp/` прогон не запускают.

| Группа | Сценарии | Когда запускать |
|---|---|---|
| `smoke` | `server`, `http`, `ws` | транспорт, статика, WS-вход, `tests/infra`, `tests/lib`, `tests/deploy`, клиент |
| `auth` | `auth`, `email` | регистрация, вход, сессии, капча, почта, коды авторизации |
| `user` | `user`, `vassals` | профиль, telegram, камера, туториал, вассалы |
| `grid` | `grid`, `grid_build`, `grid_unit`, `telegram` | клетки, здания, юниты, `states/build`, `states/unit` |
| `clans` | `clans`, `pacts`, `telegram` | кланы и пакты |
| `telegram` | `telegram` | сервис telegram, `game/services/telegram`, уведомления |
| `social` | `chat`, `mail` | чат и внутриигровая почта |
| `market` | `market` | рынок |
| `quests` | `quests` | квесты |
| `tasks` | `tasks`, `telegram` | тик, фоновые задачи, `states/resource` |
| `admin` | `admin`, `main_admin` | админка game и main |
| `ai` | `quests`, `ws`, `admin` | AI и боты (сами `ai/*` и `bots/*` вне покрытия) |
| `all` | все сценарии | полный прогон, рефакторинг, правки `tests/run.js` и `tests/groups.js` |

Правила:

- Новый сценарий обязательно добавляется в группу в `tests/groups.js`, иначе
  `--group` его не запустит; `--groups` печатает предупреждение о сценариях вне
  групп, `run.js` падает с кодом 2, если группа ссылается на несуществующий
  сценарий.
- Один сценарий может входить в несколько групп; пересечения допустимы.
- Правки в `main` и `game` проверяются своей группой, а не полным прогоном.
- Полный прогон обязателен перед вызовом `tester` и перед коммитом; в отчёте
  указывается группа и её итог, а не только общий `N/M`.

### 3.2 Фикстуры (`tests/lib/fixtures.js`)

Авторизация в main:

- `registerUser`, `loginUser`, `createGuest` — регистрация, вход, гость;
- `createMainUser()` — зарегистрированный и вошедший пользователь main без
  WS-соединения (для сценариев только по main);
- `createMainAdmin()`, `loginAdmin()`, `adminHeaders(token)` — пользователь с
  админ-флагом, вход с `TEST_ADMIN_KEY`, заголовки `x-admin-key`;
- `setMainAdminFlag(username)` — выставляет `is_admin` в Postgres;
- `exchangeCodeForToken` — `/server/connect` → `/auth/connect/:code`;
- `createFullUser({ spawn })` — полный пользователь: регистрация в main,
  обмен кода, WS-соединение с game, опционально `user_spawn`;
- `finishUser(context)` — обязательное закрытие соединения в `finally`.

Админ-канал game (подготовка состояния, без прямой правки sqlite-файла):

- `createAdminUser({ spawn })` — администратор с WS-соединением;
- `getAdmin()` / `closeAdmin()` — общий админ на процесс; в сценарии, который
  его использует, обязательно `after(async () => { await closeAdmin(); })`;
- `adminSql`, `adminQuery` (строки → объекты), `adminLua`, `adminLuaJson`
  (первая строка вывода `log(cjson.encode(...))` → объект);
- `setUserState(admin, userId, state)`, `setCellState(admin, x, y, state)`
  — только колонки из белых списков `USER_COLUMNS` / `CELL_COLUMNS`;
- `createRichUser(state)` — заспавненный игрок с заданным состоянием;
- `userCells`, `spawnCells`, `findCell`, `clearTimers`, `moveCell`,
  `freeSlotNear`, `setArmy`, `placeArmyNear` — работа с клетками и армиями.

Запросы и события:

- `requestOk(connection, type, payload, label)` — WS без ошибки, возвращает `data`;
- `expectWsError(connection, type, payload, code, label)` — WS с ожидаемой ошибкой;
- `getState(connection)` — `user_get_data`;
- `takeEvent(connection, type)` — достаёт push-событие из очереди соединения.

Почта, адреса, прочее:

- `requestBindCode`, `bindEmail`, `requestPasswordReset` — коды из писем
  стаба (`tests/tmp/logs/email_stub.log`), `readStubEmails`, `findStubEmail`,
  `extractCode`;
- `readStubTelegram`, `findStubTelegram`, `waitStubTelegram` — сообщения из
  стаба telegram (`tests/tmp/logs/telegram_stub.log`);
- `uniqueName`, `uniqueEmail`, `uniqueIp` (адреса для лимитов «на адрес»
  уникальны внутри процесса);
- `captchaHeaders()` — заголовки, которые стаб всегда принимает;
- `fetchRaw` (произвольный метод и сырое тело), `requestRawPath` (сырой путь
  запроса для проверок обхода каталога);
- `ensureMainServer(admin)` — гарантирует запись сервера с `id = 1`
  (`SERVER_ID` из тестового `.env`) в main для отчётов рейтинга;
- `tests/lib/db.js`: `postgresExec`, `postgresUpdate` — прямой доступ к
  тестовому Postgres (только для подготовки данных main).

Правила оформления (как в существующих тестах): без комментариев в логике,
пути файлов-фикстур не менять, `finally { await finishUser(...) }` везде,
уникальные имена через `uniqueName()`, никаких зависимостей между тестами.

## 4. Текущее покрытие

Все WS-обработчики game (кроме `ai/*`, `admin/bot_actions`, `admin/bots_logs` и
`admin/bots_run`) и все HTTP-эндпоинты main и game вызываются хотя бы из одного сценария.

| Файл | Группа | Тестов | Что проверяет |
|---|---|---|---|
| `admin.test.js` | `admin` | 10 | game WS `admin_*`: запрет обычному игроку, `admin_online`, `admin_notify`, `admin_kick` (закрытие 4004, оффлайн → `admin.user_not_online`), `admin_login_code`, `admin_login_as` с инкогнито и без, `admin_lua_run`, `admin_sql_run`, сохранённые скрипты, лимит сообщения 131072 |
| `bots.test.js` | `admin`, `ai` | 2 | настройка периода запуска бота: создание, обновление, валидация, расписание с учётом интервала тика |
| `auth.test.js` | `auth` | 19 | `/auth/register`, `/auth/login`, `/auth/guest`, `/auth/captcha/status` и доверенный адрес, вход администратора с ключом, полный сброс пароля (request → verify → confirm), лимит сброса 3/ч на адрес, лимит попыток кода 5, замена сессии при повторном входе, `/server/all` |
| `chat.test.js` | `social` | 8 | `chat_send`, `chat_history` |
| `clans.test.js` | `clans` | 12 | все обработчики `clans_*`: создание, вступление, приглашения и их лимит, роли, кик, бан-лист, передача главы, роспуск, вклад в казну, чат клана, настройки, лимит 20 участников |
| `email.test.js` | `auth` | 14 | `/user/email`, `/user/email/bind`, `/user/email/bind/confirm`: полный флоу, валидация, `user.email_taken`, лимит запросов 3/ч, лимит попыток 5, нижний регистр адреса |
| `grid.test.js` | `grid` | 8 | `user_spawn`, `grid_cell_buy`, подписка камеры на чанки |
| `grid_build.test.js` | `grid` | 7 | `grid_build_buy`, `grid_build_upgrade`, `grid_build_upgrade_all`, `grid_build_destroy`, `grid_destroy`, `grid_cell_revolt` |
| `grid_unit.test.js` | `grid` | 7 | `grid_unit_buy`, `grid_unit_move` (включая слияние), `grid_unit_split`, `grid_unit_attack`: захват клетки, бой, защита новичка, запреты клана и пакта |
| `http.test.js` | `smoke` | 13 | `/health` main и game, статика и админ-статика (Bearer и cookie), обход каталога, `/game/online`, `/auth/profile`, `/auth/connect/:code`, `/game/connect` без upgrade, 404 и методы, CORS preflight |
| `mail.test.js` | `social` | 14 | `mail_list`, `mail_price`, `mail_send`, `mail_read`, `mail_history`, `mail_search`, `mail_edit`, `mail_delete` |
| `main_admin.test.js` | `admin` | 10 | права (`x-admin-key`, не-админ), `/admin/servers` CRUD и валидация, публичные серверы и домены, `/admin/users` список/обновление/сессия/удаление |
| `market.test.js` | `market` | 12 | `market_list`, `market_create`, `market_my`, `market_buy`, `market_cancel`, `market_instant_sell`, конкурентные покупки одного лота |
| `pacts.test.js` | `clans` | 11 | `pact_create`, `pact_accept`, `pact_decline`, `pact_active`, `pact_incoming`, `pact_outgoing`, `pact_search` |
| `quests.test.js` | `quests` | 8 | `quests_info`, `quests_claim`, `quests_pixel`, награды и лимиты наград |
| `server.test.js` | `smoke` | 7 | `/server/connect`, `/server/auth/:code`, `/server/liders` (валидация, окно, пустая доска), `/internal/liders/report` |
| `tasks.test.js` | `tasks` | 15 | фоновые задачи game: тик (добыча, бонус клана и квесты клана, восстановление месторождений, энергия, монеты, цена клетки, рассылка `cell_update`), распад неактивных, удаление нейтральных, разблокировки зданий и юнитов, ежедневные квесты, содержание кланов, снапшоты и отчёты, очистка почты и чата, ценность игроков и отправка рейтинга в main, очистка пактов, рассылка и системные письма |
| `telegram.test.js` | `telegram` | 7 | уведомления в стаб telegram: атака (текст на двух языках, координаты, имя), восстание вассала для лорда, изгнание из клана с названием, «Новый ход» только онлайн-игрокам с `chat_id`, пропуск ботов и игроков без `chat_id`, валидация `services.telegram.send` |
| `user.test.js` | `user` | 22 | `/user/profile`, `/user/telegram`, `/user/logout`, WS `user_get_data`, `default_states`, `user_tutorial`, `user_camera`, ошибки ws |
| `vassals.test.js` | `user` | 3 | `vassal_list`, `vassal_tax` |
| `ws.test.js` | `smoke` | 7 | токен-валидации (4001), текстовый кадр, замена сессии, лимит 16 соединений на IP, гостевой `tick_info`, запреты гостю (`ws.guest_forbidden`) |

## 5. Что осталось за пределами стенда

Эти ветки нельзя достичь снаружи без изменения инфраструктуры; перечислены,
чтобы не искать их в сценариях:

- `main/services/user/cleanup_inactive.lua` и `main/tasks/**` — фоновая
  задача без HTTP- или WS-триггера (в main нет lua-раннера), интервал
  `CLEANUP_INTERVAL=3600`.
- `auth.register_limit`, `auth.guest_limit` — лимиты в тестовом `.env`
  подняты до 1000, чтобы сценарии не блокировали друг друга; ветка «лимит
  превышен» не достижима.
- `captcha.invalid`, `captcha.unavailable` (`services/captcha/verify`) — стаб
  всегда отвечает `success: true`; покрыта только ветка «капча отсутствует».
- Истечение по времени (TTL кодов писем, тикетов, кодов авторизации, заявок и
  пактов) — не ожидается, а проверяется через смежные достижимые пути:
  повторное использование, исчерпание попыток, сдвиг `expires_at` /
  `last_active_at` через админ-канал.

Особенности контракта, зафиксированные тестами как есть (код не менялся):

- `/server/liders`: `offset`, `around_rank` и `limit` больше 1 000 000 или не
  числом молча игнорируются (`libs/parse_id` отсекает их раньше проверки
  `liders.offset_invalid` / `liders.around_rank_invalid` — эти ветки
  недостижимы); пустой список `players` кодируется как `{}`, клиент это
  допускает.
- `/user/telegram` гостевой сессией возвращает 400 `user.not_found`, а не
  403 `user.guest_forbidden` как эндпоинты почты.
- `services/mail/system_send` принимает `user_id = 0` (гость) и создаёт
  системный диалог для несуществующего игрока.

## 6. Дефекты, найденные тестами

Исправлены в коде сервисов:

1. `game/services/mail/delete.lua` — список получателей читался после
   удаления диалога, поэтому push `mail_deleted` не уходил собеседнику.
2. `game/services/grid/unit/move.lua` — при слиянии армий не уменьшался
   счётчик отрядов (`services.user.squads.sub`).
3. `game/services/user/admin/kick.lua` — для оффлайн-игрока возвращался
   `user.id_invalid` вместо `admin.user_not_online`, ошибка получения
   соединений не обрабатывалась.
4. `main/rest/http/routers/...` — 7 эндпоинтов (`auth/register`, `auth/login`,
   `user/telegram`, `admin/users_update`, `server/create`, `server/update`,
   `internal/liders_report`) падали с HTML 500 на пустом или битом JSON;
   переведены на `libs/json_body` и отвечают i18n-кодом.
5. `tests/lib/http.js` — cookie отправлялся без имени (`cookie: <токен>`),
   из-за чего не работала авторизация по cookie.

## 7. Регламент работы

1. Прогон: `node tests/run.js --groups`, затем `node tests/run.js -g <группа>`
   на итерациях, полный прогон (`node tests/run.js` или `-g all`) — перед
   завершением и перед передачей работы. `--changed --plan` — быстрая проверка
   выбора без стенда. Стенд требует WSL, docker и свободных портов; параллельные
   прогоны запрещены.
2. Новый сценарий — сначала свериться с кодом сервиса (валидации и коды
   ошибок), затем писать тест и сразу добавить его имя в группу в
   `tests/groups.js`. Тесты фиксируют контракт: если тест вскрыл
   сломанное поведение, исправляется код сервиса, а не ожидание теста.
3. Не менять инфраструктуру (`infra/`, `lib/`) без необходимости; правки
   фикстур — только добавлением новых экспортов.
4. Не трогать: `game/luhtp/**`, `main/luhtp/**`, `game/services/ai/**`,
   `game/services/bots/**` (см. раздел 2).
5. Состояние game готовится только через админ-канал (`admin_sql_run`,
   `admin_lua_run`); прямая правка sqlite-файла из теста запрещена.
6. Лимит WS — 16 соединений с одного адреса (все тесты идут с 127.0.0.1),
   закрывай соединения сразу; общий админ занимает одно соединение.
7. `node tests/run.js --keep auth` оставляет стенд поднятым; на нём сценарий
   запускается напрямую из папки `tests`:
   `node --test scenarios/<имя>.test.js` — по одному файлу за запуск.
   После правки кода сервисов стенд нужно перезапустить.
8. `admin_scripts_save` обязан сопровождаться `admin_scripts_delete` в том же
   тесте; никаких `sleep`-ожиданий кроме `takeEvent(...)`.
