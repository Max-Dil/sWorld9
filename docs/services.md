# Сервисы и HTTP-эндпоинты

Три слоя: **service** (бизнес-логика) → **endpoint** (HTTP-обработчик) →
**router** (группа путей). Плюс middleware. Всё это — простые Lua-модули.

## 1. Сервис (бизнес-логика)

Паттерн: модуль возвращает **одну функцию**. Конвенции:

- Валидация аргументов по шагам, каждая ошибка логируется и возвращает
  `nil, "<домен>.<код>"` (строковый код, никаких исключений наружу).
- Успех: `true` или строка БД (`row`).
- Логи: `warning` — ошибка входных данных, `error` — ошибка БД/инфраструктуры,
  `info` — успешное действие.
- Тег лога — `[путь/от/корня/сервиса.lua]` + описание + значения.
- Конфиг читается при загрузке модуля; отсутствие обязательного ключа — `error()`
  (fail-fast, сервис не должен работать без конфига).

Шаблон нового сервиса `main/services/<домен>/<действие>.lua`:

```lua
local action = function (arg1, arg2)
    if type(arg1) ~= "number" or arg1 % 1 ~= 0 then
        logs:write("warning", string.format(
            "[services/<домен>/<действие>.lua] Некорректный идентификатор. arg1: %s",
                tostring(arg1)))
        return nil, "<домен>.id_invalid"
    end

    local row, err, state = postgres:query_one([[
        SELECT id, username FROM users WHERE id = $1
    ]], arg1)

    if not row then
        if err or state then
            logs:write("error", string.format(
                "[services/<домен>/<действие>.lua] Ошибка запроса. arg1: %s, error: %s, sqlstate: %s",
                    tostring(arg1), tostring(err), tostring(state)))
            return nil, "<домен>.query_failed"
        end
        return nil, "<домен>.not_found"
    end

    logs:write("info", string.format(
        "[services/<домен>/<действие>.lua] Действие выполнено. id: %s",
            tostring(row.id)))

    return row
end

return action
```

Различение «пустой результат» и «ошибка БД» в postgres: `query_one` возвращает
`nil` в обоих случаях, ошибка видна по ненулевым `err`/`state`. Для boolean-сервисов
(пример — `services/admin/is_admin.lua`) нормальный отрицательный ответ — это
`(false, nil)`, реальная ошибка — `(false, "код")`.

Уникальные ограничения отлавливаются по SQLSTATE `23505`:

```lua
if tostring(state) == "23505" then
    return nil, "user.nickname_taken"
end
```

Требования AGENTS.md: **на бэкенде логировать и валидировать всё** — в каждом
сервисе и в каждом обработчике. Валидация `type(x)`, диапазоны (`len`, 1..65535),
формат (`string.match`), целочисленность (`x % 1 ~= 0`).

## 2. HTTP-эндпоинт

Файл `rest/http/routers/<группа>/endpoints/<действие>.lua`.
Сигнатура: `function(req, res)`. Возвращаемое значение игнорируется —
ответ формируется только через `res` (chaining, каждый метод возвращает `self`).

Обязательные шаги:

1. Взять IP: `req.headers["x-real-ip"] or "unknown"` (заголовки в нижнем регистре).
2. Прочитать тело: `req:json()` (или `req.params`, `req.query`).
3. Валидировать всё → при ошибке `logs:write("warning", ...)` + `res:status(400):json({code = "..."} )`.
4. Вызвать сервис(ы) → `local result, err = service(...)`;
   при ошибке `logs:write("error", ...)` + `res:status(500):json({code = err})`.
5. Ответ: `res:status(200):json({...})`.

Реальный пример — `main/rest/http/routers/auth/endpoints/login.lua`:

```lua
local login = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown"
    local body = req:json()

    if not body.identifier or not body.password then
        logs:write("warning", string.format(
            "[main.rest.http.routers.auth.endpoints.login] Логин и пароль обязательны Host: %s",
                host))
        return res:status(400):json({code = "auth.login_password_required"})
    end

    local user_id, err = user_get_id(body.identifier)
    if not user_id then
        logs:write("error", string.format(
            "[main.rest.http.routers.auth.endpoints.login](1) Error: %s, Host: %s",
                tostring(err), host))
        return res:status(500):json({code = err})
    end

    luhtp.sleep(math.random(1, 500))

    local is_valid, valid_err = user_verify(user_id, body.password)
    if not is_valid then
        logs:write("error", string.format(
            "[main.rest.http.routers.auth.endpoints.login](2) Error: %s, Host: %s",
                tostring(valid_err), host))
        return res:status(401):json({code = "auth.user_not_found"})
    end

    local token, session_err = session_create(user_id)
    if not token then
        logs:write("error", string.format(
            "[main.rest.http.routers.auth.endpoints.login](3) Error: %s, Host: %s",
                tostring(session_err), host))
        return res:status(500):json({code = session_err})
    end

    return res:status(200)
        :json({
            token = token,
            code = "auth.welcome"
        })
end

return login
```

Конвенции эндпоинтов:

- Код ошибки кладётся в JSON-поле `code` (`"auth.login_password_required"` и т.п.).
- Нумерация точек ошибок в логах: `(1)`, `(2)`, `(3)` по порядку вызовов сервисов.
- Anti-timing-задержка `luhtp.sleep(math.random(1, 500))` между проверкой
  существования пользователя и проверкой пароля.
- Обработчик вызывается через `pcall(route_handler, req, res, client)`; исключение
  внутри → клиенту 500, в лог `"Handler error"`. Ненайденный маршрут → 404.
- Клиенту можно получить `req.params.name` (`:name` в пути, максимум 8 на маршрут).

## 3. Роутер

Модуль возвращает функцию, принимающую `app`. Группы задают префикс пути.

```lua
local register = require("rest.http.routers.auth.endpoints.register")
local login = require("rest.http.routers.auth.endpoints.login")

local auth = function (app)
    local group = app:group("/auth")
    group:post("/register", register)
    group:post("/login", login)
end

return auth
```

Вложенные группы (`main/rest/http/routers/admin/admin.lua`):

```lua
local admin = function (app)
    local group = app:group("/admin")

    local servers = group:group("/servers")
    servers:get("", server_all)
    servers:get("/", server_all)
    servers:post("", server_create)
    servers:put("/:id", server_update)
    servers:delete("/:id", server_remove)
end

return admin
```

Нюансы:

- Пустой путь `""` и `"/"` после группы регистрируют оба варианта — так делает
  существующий код (`/admin` и `/admin/`).
- Динамические параметры: `:name` → `req.params.name`, паттерн `([^/]+)`,
  максимум 8 параметров.
- Методы: `get, post, put, delete, patch, head, options`. Других нет.
- Per-route middleware не существует — middleware только глобальные (`app:use`).
- Роутеры регистрируются в `rest/http/server.lua` после всех middleware.

## 4. Middleware

Сигнатура: `function(req, res, next)`. Регистрация: `app:use(fn)` в
`rest/http/server.lua`. Порядок = порядок `use`.

Два паттерна:

**«Мягкий» — никогда не прерывает** (`rest/middleware/authorization.lua`).
Проверяет токен и кладёт данные в `req` для следующих слоёв:

```lua
local authorization = function (req, res, next)
    local header = req.headers.authorization

    if not header then
        return next()
    end

    local prefix = "Bearer "
    local token_start = string.find(header, prefix, 1, true)

    if not token_start or token_start ~= 1 then
        return next()
    end

    local token = string.sub(header, #prefix + 1)

    if token == "" or #token > 256 then
        return next()
    end

    local user_id, err = session_get_id(token)

    if not user_id then
        logs:write("warning", string.format(
            "[rest/middleware/authorization] Не удалось проверить сессию. error: %s",
                tostring(err)))
        return next()
    end

    req.user_id = user_id
    req.token = token

    next()
end

return authorization
```

**«Жёсткий» — прерывает запрос ответом** (`rest/middleware/admin.lua`).
Прерывание = записать `res` и **не** вызывать `next()`:

```lua
local admin = function (req, res, next)
    local path = req.path or ""

    if string.sub(path, 1, 7) ~= "/admin/" and path ~= "/admin" then
        return next()
    end

    local user_id = req.user_id

    if not user_id then
        return res:status(401):json({code = "common.not_authorized"})
    end

    local allowed, err = admin_is_admin(user_id)

    if not allowed then
        if err then
            return res:status(500):json({code = err})
        end
        return res:status(403):json({code = "common.access_denied"})
    end

    next()
end

return admin
```

Правила:

- Если middleware заполнил `res.body`, роутер пропускается (это механизм
  прерывания и статики).
- `next()` защищён от двойного вызова; исключение в middleware → клиенту
  `500 Middleware Error`, соединение закрывается.
- Передача данных дальше — поля на `req` (`req.user_id`, `req.token`),
  контекста/locals нет.
- Пост-обработка: вызвать `next()` первым, логировать после
  (пример — `rest/middleware/log.lua`, access-лог в combined-формате).

## 5. Чек-лист: новый HTTP-эндпоинт

1. `services/<домен>/<действие>.lua` — бизнес-логика с валидацией и логами.
2. `rest/http/routers/<группа>/endpoints/<действие>.lua` — обработчик.
3. Регистрация в `<группа>/<группа>.lua` (при новой группе — создать и
   подключить в `rest/http/server.lua`).
4. Добавить ключи `.env`, если нужны, и в `deploy/.env.example` одновременно.
5. Проверить, что путь не пересекается со статикой и не попал под admin-защиту
   случайно (префикс `/admin` — только для админ-роутов).
