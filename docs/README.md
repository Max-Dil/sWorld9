# Документация разработки sWorld9

Внутренняя документация для разработки. Папка не отслеживается git.
Описание игровых механик — в [GAME.md](../GAME.md), правила разработки — в [AGENTS.md](../AGENTS.md).

## Содержание

| Файл | О чём |
|---|---|
| [architecture.md](architecture.md) | Архитектура: два сервиса, потоки данных, авторизация, структура репозитория |
| [services.md](services.md) | Как создавать сервисы, HTTP-эндпоинты, роутеры и middleware |
| [websocket.md](websocket.md) | Как создавать WebSocket-обработчики, broadcast, подписки на чанки |
| [database.md](database.md) | PostgreSQL, Redis, SQLite: API, транзакции, миграции |
| [luhtp-api.md](luhtp-api.md) | Справочник веб-фреймворка luhtp |
| [config.md](config.md) | Конфигурация: .env, libs/config, все ключи обоих сервисов |
| [conventions.md](conventions.md) | Конвенции проекта: коды ошибок, логирование, стиль |
| [roadmap.md](roadmap.md) | Что делать дальше по игре + известные проблемы и долги |

## Стек

- **LuaJIT** + **lunet** — рантайм с event-loop на корутинах (запуск `./lunet main.lua` из корня сервиса)
- **luhtp** — свой HTTP/WS-фреймворк, копия лежит в каждом сервисе (`main/luhtp/`, `game/luhtp/`)
- **main** — PostgreSQL + Redis
- **game** — SQLite (файл, WAL)

## Минимальная карта проекта

```
main/
  main.lua                    точка входа
  deploy/.env                 конфиг
  db/postgres/, db/redis/     обёртки БД
  libs/                       config, env, uuid, xss, base64, scram_pbkdf2
  rest/http/server.lua        сборка приложения (middleware + роутеры)
  rest/http/routers/<группа>/ auth, server, user, admin
  rest/middleware/            log, static, authorization, admin
  services/                   бизнес-логика: user/, server/, admin/

game/
  main.lua                    точка входа
  deploy/.env                 конфиг
  db/sqlite/                  обёртка SQLite + миграции
  libs/                       config, env, luaser, uuid, generate_name, hex_color
  rest/http/                  auth (connect, profile), game (WS connect)
  rest/ws/                    обработчики и модули WS (см. websocket.md)
  services/                   grid/ (build, unit, cell, city), user/, main/, transaction
  states/                     игровые конфиги-таблицы баланса
```

## Как запустить

Из корня сервиса (путь `deploy/.env` относительный):

```
./lunet main.lua
```

Порты по умолчанию: main — 8080, game — 8081 (см. `deploy/.env.example`).
