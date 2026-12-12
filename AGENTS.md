# Правила и требования в написании кода ММО стратегии 'sWorld'

## Сервисы игры
### Main
Мастер сервис игры.
Использует: Luajit, Postgsql, Redis, Docker, Luhtp.
Не забываем что postgsql асинхронный и могут возникать гонки данных, поэтому оборачиваем
опасные места в транзакции.
Схема бд в main\db\postgres\utils\migration.lua
Переводы i18n в main\client\js\i18n\locales (ru.js, en.js)

### Game
Сервис игры, в нем основная логика самой игры.
Использует: Luajit, Sqlite, Luhtp
Sqlite у нас синхронный, поэтому гонок данных нету. Также sqlite у нас использует пул кешированных
подготовленных sql запросов, так что finalize вызывать не нужно.
Если сервис в game получает или изменяет данные игрока то используем сервисы user_get_key, user_set_key,
аналогично если получаешь или изменяешь данные клеток используем сервисы grid_get_key, grid_set_key.
Схема бд в game\db\sqlite\utils\migration.lua
Переводы i18n в game\client\js\i18n\locales (ru.js, en.js)

### Email
Микро сервис что позволяет рассылыть письма на email почты.
Использует: Rust, tiny_http

### Telegram
Микро сервис бота и уведомлений в Telegram.
Использует: Rust, tiny_http, ureq.
Принимает `POST /api/send` с `chat_id` и готовым текстом, очередь отправляет
сообщения с ограничением скорости через Bot API. Опрашивает бота и отвечает
игроку его `chat_id` для профиля. Тексты событий собирает game в
`game/services/telegram` (`notify/attack`, `notify/revolt`, `notify/turn`,
`notify/clan_kick`). Настройки — `telegram/config.env` (JSON), адрес в game —
`TELEGRAM_URL`. Описание — `telegram/README.md`.

### Captcha
Своя система капчи, это отдельный закрытый репозриторий.
Используется: Luajit, Luhtp

### Backup
Резервное копирование: сервис хранения и агент.
Использует: Rust, tiny_http, ureq, systemd.
`backup/service` принимает архивы и хранит их с ротацией, `backup/agent` забирает
бекапы у game и main и отправляет в сервис. Снимки sqlite делает сам game
постранично (`game/services/backup`, `game/tasks/works/backup.lua`,
`game/db/sqlite/backup.lua`), архив для скачивания отдают эндпоинты
`/internal/backup/*` в `game/rest/http/routers/internal`. main собирает бекап
только bash-скриптом `main/scripts/backup.sh`. Запуск и остановка —
`backup/up.sh` и `backup/stop.sh`, юниты в `backup/deploy`. Описание —
`backup/README.md`.

## Технологии
Веб сервер это luhtp, закрытый фреймворк собственной разработки на ядре lunet (https://github.com/Max-Dil/lunet).
В main/deploy, game/deploy лежат файлы конфигурации и секретов .env, .env.example (пример конфигурации). Наш бекенд
позволяет читать их при помощи game/libs/config и main/libs/config.
Наш sqlite делает сброс на диск раз в 3 секунды, синхронный, использует пул кешированных подготовленных sql запросов.

## Правила
Следуй этим правилам.
- Изменять код luhtp запрещается (это папки game/luhtp, main/luhtp).
- Комментарии в коде запрещены, но вначале каждого файла с кодом нужно писать полный путь к файлу.
- В конце файлов не делай перевод строки - файл заканчивается последним символом кода, без пустой строки после него.
- Сервисы main, game, email и telegram должны быть полностью независимыми и им нельзя использовать скрипты друг друга.
- Все ошибки что мы получили должны быть обработаны и записаны в логи.
- Наш код должен по максимуму экономить gc, надо использовать эффективные алгоритмы и меньше создавать новых таблиц, при этом
нельзя создавать много таблиц для кеша что живут долгое время. Если функция возращает 1 значение, не надо создавать для нее отдельную таблицу.
- http эндпоинтам, websocket обработчикам запрещено напрямую обращаться к базе данных, они обращаются только к сервисам (game/services и main/services).
- Делать коммиты без разрешения, я тебе говорю сделать коммит, ты проверяешь изменения в файлах, добавляешь в коммит только свои изменения (однако я могу написать что я изменил и ты это тоже добавляешь в свой коммит), пишешь подробный текст коммита и делаешь git commit, после коммита ты делаешь git push origin develop и говоришь работа окончена.

## Шаблоны
Строго следуй шаблонам.

### HTTP
Находятся в rest/http/routers (в сервисах game, main).
Там лежат папки роутеров. Папка называется именем пути в роутере,
в таких лежат .lua файлы с именем роутера в них мы подключаем HTTP эндпоинты (они в роутере в папке endpoints) к
к самим роутерам и пишем тип HTTP запроса (GET, POST, HEAD...).

#### HTTP роутер
-- тут полный путь к файлу роутера от корневой директории, например game/rest/http/routers/test/test.lua
local hello = require("rest.http.routers.test.endpoints.hello")
local hello2 = require("rest.http.routers.test.endpoints.hello2")

-- тут константы не создаем никакие

local test = function (app)
    local group = app:group("/test")
    group:get("/hello", hello) -- подключение эндпоинты к группе роутера (методы get, post, put, delete и другие)
    group:get("/hello2", hello2)
end

return test -- возращаем только функцию

#### HTTP эндпоинт
-- тут полный путь к файлу роутера от корневой директории, например game/rest/http/routers/test/endpoints/hello.lua
local print_hello = require("services.print.hello") -- подключаем сервисы и нужные скрипты (переменную называем в соотвествии с путем импорта)
local logs = require("luhtp.logs")

-- тут константы не создаем никакие
-- никаких доп функций

local hello = function (req, res)
    local host = req.headers["x-real-ip"] or "unknown" -- так мы получаем ip адрес, в будущем будет стоять nginx

    local hello_message, err = print_hello()

    if not hello_message then
        logs:write("error",
            string.format("[game/rest/http/routers/test/endpoints/hello] Ошибка при получении сообщения привествия: %s",
                tostring(err))) -- при ошибке делай всегда лог и собирай как можно больше технической информации
        return res:status(400):json({ error = err or "код неизвестной ошибки"}) -- все результаты и ответы должны возрщааться как i18n коды и переводитсья на клиенте
    end

    logs:write("info", string.format(
        "[game/rest/http/routers/test/endpoints/hello] Отправлено сообщение привествия. IP: %s",
            host)) -- в конце эндпоинта при успехе обязательно логируй info лог

    return res:status(200):json({ message = hello })
end

return hello -- возращаем только функцию

### Websocket обработчик
Есть только в game сервисе, находятся в папке rest/ws/handlers/messages, в rest/ws/handlers/handlers.lua подключение всех обработчиков наружу.
В каждом webosocket обработчике делай валидации значений что прислал клиент, ws валидировать не нужно.
Пример:
-- game/rest/ws/handlers/messages/user/get_data.lua
local user_get = require("services.user.get")
local logs = require("luhtp.logs") -- тут подключение нужных модулей

local get_data = function (result, _, ws)
    local user_id = ws.user_id -- в ws лежат данные подключения их структуру можно увидеть в game/rest/http/routers/game/endpoints/connect.lua

    local user_data, err = user_get(user_id)
    if not user_data then
        logs:write("error",
            string.format("[rest/ws/handlers/messages/user/get_data.lua] Не удалось получить данные пользователя: %s",
                tostring(err)))
        result.error = err
    end

    -- info логи должны быть в сервисах, но здесь тоже создавай их после успешной отработки веб сокет обработчика

    result.data = user_data -- возращаем ответ
end

return get_data

### Сервис
Это функции что работают с базой данных и имеют основную бизнес логику.
Все параметры валидируй вначале сервиса, даже если их уже валидировал websocket обработчик.
Возращай result (одно значение или таблица если значений больше 1), err (nil или строка с кодом ошибки).
Пример сервиса:
-- game/services/grid/cell/check.lua
local sqlite = require("db.sqlite.sqlite")
local logs = require("luhtp.logs")

-- тут не создавай константы и доп функции

local check = function (x, y)
    if type(x) ~= "number" or x % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/check.lua] Позиция x должна быть целым числом. X: %s, Тип: %s",
                tostring(x), type(x)))
        return nil, "common.x_invalid"
    end
    if type(y) ~= "number" or y % 1 ~= 0 then
        logs:write("warning",
            string.format("[services/grid/cell/check.lua] Позиция y должна быть целым числом. Y: %s, Тип: %s",
                tostring(y), type(y)))
        return nil, "common.y_invalid"
    end

    local stmt, err = sqlite:prepare([[
        SELECT 1 FROM cells
        WHERE x = ? AND y = ?;
    ]])

    if not stmt then
        logs:write("error",
            string.format("[services/grid/cell/check.lua] Ошибка подготовки запроса к бд. Ошибка: %s",
                tostring(err)))
        return nil, "common.prepare_failed"
    end

    stmt:bind_values(x, y)

    return stmt:step() == sqlite.ROW
end

return check -- возращаем одну функцию

Каждый сервис должен быть одной функцией, если он требует много действий создавай новую папку где создавай все методы сервиса.
Делай чтобы каждый сервис возращал одну функцию, реализовывал одну вещь. Если у сервисов одного типа есть общие константы тогда 
выноси их в файл constants.lua в папке сервиса.

### Запись лога
Логи пиши по разному в зависимости от количества параметров.
Если параметров нету то лог пишется в одну строку:
logs:write("тип лога", "текст")
Если лог имеет хотябы один параметр тогда используй только string.format и следуй следующему шаблону:
logs:write("тип лога",
    string.format("текст с параметрами",
        параметры все в одну строку))
Логи с параметрами пиши строго в 3 строки.

Сообщения логов создавай со следующей структурой:
[путь к файлу, пути через /] Сообщение. параметры

Пример лога:
logs:write("info",
    string.format("[services/grid/cell/create.lua] Создана новая клетка. X: %d, Y: %d, User_ID: %d, Invader_ID: %s",
        x, y, user_id, tostring(invader_id)))

## Тестирование
Основной способ проверки — тестовый модуль `tests/`. Он сам поднимает изолированный
стенд: контейнеры PostgreSQL и Redis (tests/deploy/docker-compose.test.yml), стабы
captcha, email и telegram, сервисы main и game на тестовых портах, затем прогоняет сценарии
из `tests/scenarios` через `node --test`. После прогона стенд автоматически
останавливается, `.env` сервисов восстанавливаются.

Сценарии объединены в группы (`tests/groups.js`). На итерациях запускается только
затронутая группа, полный прогон — перед передачей работы `tester` и перед коммитом.
Это правило обязательное: полный прогон на каждой мелкой правке запрещён, точечный
прогон вместо полного перед сдачей тоже запрещён.

Правила работы с тестами:
- Код тестов — JavaScript, используется только `node:test` и хелперы `tests/lib` (`assert.js`, `fixtures.js`, `http.js`, `ws.js`, `luaser.js`). Новые npm-зависимости без разрешения не добавлять.
- Новое поведение обязательно покрывается сценарием: файл `tests/scenarios/<домен>.test.js`.
- Новый сценарий сразу добавляется в группу в `tests/groups.js`. Сценарий вне группы `--group` не запустит, `--changed` его не найдёт; `--groups` печатает такие сценарии как предупреждение.
- Оформление файлов тестов такое же, как у игрового кода: первая строка — путь к файлу, в конце файла нет пустой строки.
- Сценарии выполняются строго последовательно, один прогон — один стенд, параллельные прогоны запрещены.
- Тесты фиксируют контракт, а не подгоняются под сломанный код игры.
- Если правка задела несколько доменов, запускаются все затронутые группы: `-g grid,clans` или `--changed`.
- В отчёте указывается группа и её итог (`grid: 22/22`), а не только общий `N/M`.

Команды запускать из корня репозитория в PowerShell (node установлен в Windows, wsl не используется). Docker должен быть запущен. Если `tests/node_modules` отсутствует, сначала выполнить `npm install` в папке `tests`.

Группы, сценарии и пути, которые их требуют:
```
node tests/run.js --groups
```

| Группа | Сценарии | Какие правки требуют прогона |
|---|---|---|
| `smoke` | `server`, `http`, `ws` | транспорт, статика, WS-вход, `tests/infra`, `tests/lib`, `tests/deploy`, `main/main.lua`, `game/main.lua`, клиент |
| `auth` | `auth`, `email`, `consent` | регистрация, вход, сессии, капча, почта, коды авторизации, согласия, юридические документы |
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

Список сценариев:
```
node tests/run.js --list
```

Порядок проверки на правках:
1. Выбор групп по изменённым файлам без запуска стенда (быстро, docker не нужен):
```
node tests/run.js --changed --plan
```
Правки `*/db/*/utils/migration.lua`, `*/deploy/.env.example`, `tests/run.js` и `tests/groups.js` перечислены в `globalAreas` (`tests/groups.js`) и всегда запускают все сценарии. Новые файлы сервисов нужно добавлять в `areas` своей группы, иначе `--changed` не увидит их и поднимет весь стенд.
2. Прогон затронутой группы:
```
node tests/run.js -g grid
```
3. При FAIL — исправить и повторить группу. Для быстрой остановки на первой ошибке добавить `--fail-fast`.
4. Полный прогон перед вызовом `tester` и перед коммитом (синтаксис tests -> БД -> стабы -> main -> game -> сценарии -> teardown):
```
node tests/run.js
```

Прогон нескольких групп, отдельных сценариев по именам и проверка выбора:
```
node tests/run.js -g grid,clans
node tests/run.js auth grid
node tests/run.js --plan -g market
```

Оставить стенд запущенным после прогона для ручной проверки (адреса main и game выводятся, остановка по Ctrl+C):
```
node tests/run.js --keep -g smoke
```

Каждый сценарий в отчёте печатает PASS или FAIL, при ошибке выводятся последние 30 строк логов сервисов. Итог прогона — строка вида `Итого: N/M прошло`. Прогон считается пройденным только при `N == M`; любой FAIL обязателен к разбору и исправлению до полного прогона.

Быстрая проверка синтаксиса без стенда (перед прогоном тестов), одной командой:
```
$bad = 0; Get-ChildItem game, main -Recurse -Filter *.lua | Where-Object { $_.FullName -notmatch '[\\/]luhtp[\\/]' } | ForEach-Object { luajit -bl $_.FullName | Out-Null; if ($LASTEXITCODE -ne 0) { Write-Host "ERROR: $($_.FullName)"; $bad++ } }; Get-ChildItem game/client/js, main/client/js -Recurse -Filter *.js | ForEach-Object { node --check $_.FullName; if ($LASTEXITCODE -ne 0) { Write-Host "ERROR: $($_.FullName)"; $bad++ } }; if ($bad -eq 0) { 'SYNTAX_OK' } else { "SYNTAX_FAIL: $bad" }
```

## Юридические документы и согласия

Политика конфиденциальности и Условия использования — генерируемые страницы.
Источник текста: `main/config/legal/privacy.txt` и `main/config/legal/terms.txt`.
Источник значений: `main/config/legal.lua` (реквизиты оператора, версия документа,
возрастной порог, порядок возврата, третьи лица) и `main/config/retention.lua`
(сроки хранения). В текстах используются токены вида `{{operator.name}}` и
`{{retention.log_retention_days}}`, подстановка выполняется генератором.

Сборка страниц (из папки `main`):
```
luajit tools/legal/render.lua
```

Проверка, что страницы в `main/client` соответствуют исходникам (код возврата 1 при расхождении):
```
luajit tools/legal/render.lua --check
```

Правила:
- Не править `main/client/privacy.html` и `main/client/term.html` руками — изменения потеряются при следующей сборке.
- Менять сроки хранения только в `main/config/retention.lua`: те же числа попадают в документы, фоновые задачи и сервисы.
- При изменении текста документов поднимать `policy_version` в `main/config/legal.lua`: сервер начнёт требовать повторное согласие.
- Реквизиты оператора заполняются только в `main/config/legal.lua`; пустое значение выводится в документе как «не заполнено», и это блокирует публикацию.
- Генератор проверяет формат заполненных реквизитов (ИНН — ровно 12 цифр, e-mail — с доменом) и при ошибке не собирает страницы, возвращая код 1. Опечатка в реквизитах не попадёт в документы.

## Административный доступ

Ключей два, и они не взаимозаменяемы:

- **Сессионный ключ** `admin_key` — выдаётся сервером в HttpOnly-cookie (`POST /auth/admin/key`), в JavaScript недоступен, ротируется при каждом входе, привязан к учётной записи, IP и User-Agent. Только его принимают админ-эндпоинты, и только из cookie.
- **Мастер-ключ** `ADMIN_KEY` из `.env` — подтверждает вход администратора. Форма входа поля для него не содержит: администратор сохраняет его в браузере один раз.

```
localStorage.setItem('adminMasterKey', '<значение ADMIN_KEY>')
```

`main/client/js/pages/login.js` читает `adminMasterKey`, отправляет его в теле `POST /auth/login` и при `is_admin` запрашивает сессионный ключ. Заголовок `X-Admin-Key` и localStorage для админ-эндпоинтов не работают. Чтобы сбросить доступ: `localStorage.removeItem('adminMasterKey')`.

Не делай release сборки клиента, код клиента пиши по правилам написания кода на фронтенде.

Шаблон нового сценария:
```
// tests/scenarios/example.test.js
import { test } from "node:test";
import { createMainClient, uniqueName, captchaHeaders } from "../lib/fixtures.js";
import { assertStatus, assertCode } from "../lib/assert.js";

test("example: <что проверяет>", async () => {
    const client = createMainClient();
    const response = await client.post("/<путь>", { <поля> }, { headers: captchaHeaders() });
    assertStatus(response, 200, "<метка>");
});
```

После создания файла добавить имя сценария в группу в `tests/groups.js` и проверить:
```
node tests/run.js --groups
```

## Правила написания кода на фронтенде
Фронтенд пишем на HTML5, CSS3, Javascript ECMAScript 2024/2026.
Следуй этим правилам.
- Код пиши без комментариев, однако вначале файла оставляй относительный путь от папки client.
- Стили (CSS3) пишем без рызмытостей, без свечения. Запрещены text-shadow, box-shadow, blur.
- Скрипты (Javascript ECMAScript 2024/2026) пиши строго сверху вниз без прыжков по коду, даже если код функции станет больше, меньше разбивай функции на дополнительные. Код старайся писать с низкой нагрузкой нв GC, используй современные быстрые функции и методы.
- В конце файлов не делай перевод строки - файл заканчивается последним символом кода, без пустой строки после него.
- В luajit переменные пишем по концепции snake_case
- В javascript по концепции camelCase