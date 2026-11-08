# Конвенции проекта

## Жёсткие правила (AGENTS.md)

- Код пишется **без комментариев**.
- Изменять `luhtp` нельзя (ни в `__luhtp`, ни копии в сервисах). `captcha` —
  использовать, не менять.
- Подключать файлы одного сервиса в другой запрещено — сервисы независимы.
- Конфиг — только `.env` + `libs/config`, никаких `conf/*.json`.
- На бэкенде логировать и валидировать **всё** — в каждом сервисе и в каждом
  обработчике веб-сокета.

## Коды ошибок

Строковые коды вида `<домен>.<что_случилось>`. Кладутся в JSON-поле `code`
(HTTP) или в поле `error` WS-ответа. Домены:

- `common.*` — общие: валидация, БД, не хватает ресурсов
  (`common.user_id_invalid`, `common.prepare_failed`, `common.execute_failed`,
  `common.not_enough_resources`, `common.deduct_failed`,
  `common.player_not_found`, `common.not_authorized`, `common.access_denied`)
- `auth.*` — авторизация (`auth.login_password_required`, `auth.invalid_code`)
- `user.*` — пользователи (`user.nickname_taken`, `user.id_not_number`)
- `server.*` — игровые серверы (`server.domain_taken`)
- `main.*` — связь game → main (`main.unavailable`, `main.session_not_found`)
- `ws.*` — WebSocket (`ws.too_many_connections`, `ws.handler_not_found`,
  `ws.message_too_large`, `ws.decode_failed`)
- `grid.*` — клетки/карта (`grid.cell_exists`, `grid.key_invalid`)
- `build.*`, `unit.*`, `city.*` — здания, юниты, города
  (`build.price_level_missing`, `unit.type_unknown`, `city.create_failed`)

Возврат `nil, "код"` (или `false, "код"`) при ошибке; `false, nil` —
нормальный отрицательный ответ (пример: `is_admin`). Клиент-спецкод:
`common.*`, `auth.*`, `main.*` в WS рвут соединение — использовать только для
фатальных случаев.

## Логирование

- API: `logs:write(level, message)` — оба аргумента строки, уровни
  `info` / `warning` / `error` / `access` / `debug`.
- Тег — путь модуля в квадратных скобках: `[services/user/create.lua]`,
  `[main.rest.http.routers.auth.endpoints.login]`.
- `warning` — некорректные входные данные; `error` — сбой БД/сервиса/скрипта;
  `info` — успешное значимое действие; `access` — access-лог HTTP.
- В string.format подставлять значения (`tostring`), не интерполировать
  произвольные строки из запроса без санитизации (см. `safe_field` в log.lua).
- Нумерация точек ошибок в эндпоинтах: `(1)`, `(2)`, `(3)` по порядку вызовов.
- Логи пишутся в `logs/<level>.log`, ротация при 5 МБ.

## Валидация

- Каждое поле из запроса проверяется: `type(x)`, длины, диапазоны,
  `string.match` на формат, целочисленность `x % 1 ~= 0`.
- Ресурсы/координаты — всегда неотрицательные целые в разумных пределах.
- Токены ≤256, WS-сообщения ≤500 байт, коды ≤64.
- Валидация в сервисе, а не только в обработчике: сервис сам защищён от
  неправильных аргументов.

## Стиль кода

- Lua, отступы 4 пробела.
- Модуль — локальные функции + `exports`/возврат функции.
- Имена файлов/папок в нижнем регистре, snake_case: `rest/http/routers/auth/endpoints/login.lua`.
- require по полному пути от корня сервиса: `require("services.grid.build.buy")`.
- pcall для C-модулей: `pcall(redis.command, redis, ...)`.
- Никаких yield-вызовов внутри pcall.
- Динамический SQL — только имена колонок из `states.*`/списка, значения через bind.

## states/ — баланс игры

- Чистые Lua-таблицы без логики: `states/build/type_id.lua` (имя→ID),
  `id_type.lua` (обратная карта, генерируется циклом), цены, рост, лимиты,
  статы юнитов, снаряды, способности.
- Используются сервисами для валидации и расчётов и целиком отдаются клиенту
  WS-обработчиком `default_states` (клиент загружает конфиги один раз при входе).
- Новая фича с балансом = новая таблица в `states/` + включение в `default/states.lua`.

## Именование message-типов WS

- Поле `type` совпадает с именем экспорта в `handlers.lua`
  (`exports.default_states` ↔ `type = "default_states"`).
- Рекомендация: `<домен>_<действие>` — `grid_chunk`, `grid_build_buy`,
  `unit_move`.
- Ответ: `{ request_id, type, data | error }`.

## Git

- Ветка разработки — `develop`, основная — `main`.
- `commit.bat "название"` — add + commit + push в develop.
- `.env`, `*.db`, `bin/`, `lunet`, логи, `__old`, `__luhtp`, `opencode.json`,
  `/docs` — вне git.
