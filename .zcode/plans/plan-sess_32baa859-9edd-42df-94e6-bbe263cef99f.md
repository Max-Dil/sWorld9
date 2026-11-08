# Система переводов (i18n) для sWorld9

## Контекст

В проекте нет никакой локализации: все пользовательские строки захардкожены по-русски в HTTP-эндпоинтах (`res:json({message = "..."})`), в сервисах (конвенция `return nil, "Русский текст"`), в WS-обработчиках и в клиентских HTML/JS. Нужна быстрая и удобная система переводов ru/en с возможностью легко добавлять/удалять языки и ключи, применённая ко всему проекту. По ответам пользователя: языки **ru + en**, язык серверных сообщений определяется из **Accept-Language**, перевод серверных сообщений — **на сервере**.

Ограничения: сервисы независимы (нельзя требовать файлы одного сервиса в другом) → i18n-либа дублируется в `main/` и `game/` (как уже сделано с `libs/config.lua` и т.п.). Luhtp не трогаем. Комментарии в коде не пишем. Бэкенд — LuaJIT без сборки, фронт — vanilla JS без бандлера, поэтому система должна быть «плоской»: обычные таблицы + один lookup.

## Формат ключей

Плоские ключи с точкой: `"auth.login_required"`, `"user.nickname_empty"`, `"ws.unknown_type"`. Группы: `common.*`, `auth.*`, `user.*`, `server.*`, `admin.*`, `ws.*`, `grid.*`, `build.*`, `cell.*`, `city.*`, `unit.*`, `errors.*`. Плейсхолдеры — `{name}` (например, `"Добро пожаловать {name}."`). Логи остаются как есть (русские) — они для разработчиков, не переводятся.

## Бэкенд (одинаково в main и game)

**1. `libs/i18n.lua`** (новый, копия в каждом сервисе):
- при require загружает `locales.ru` / `locales.en` (require кэшируется → нулевая цена дальше);
- `i18n.t(lang, key, params)` — lookup `locales[lang][key] or locales[default][key] or key`, подстановка `{name}` через gsub; неизвестный ключ возвращает сам ключ (безопасный fallback);
- `i18n.translator(lang)` — возвращает замыкание `t(key, params)`, чтобы в эндпоинте делать один вызов;
- `i18n.locale(req)` — парсит `Accept-Language` (q-значения, основной субтег) и возвращает поддерживаемый язык, иначе дефолт из `I18N_DEFAULT_LOCALE` (env, по умолчанию `ru`);
- `i18n.lang_from_header(value)` — то же для WS (connect получает header при upgrade).

**2. `locales/ru.lua` и `locales/en.lua`** (новые, в корне каждого сервиса) — `return { ["auth.login_required"] = "...", ... }`. Добавление языка = новый файл + одна строка в `libs/i18n.lua`; удаление = удалить файл и строку.

**3. Миграция строк:**
- **Сервисы** (`main/services/**`, `game/services/**`) вместо русского текста возвращают **ключ**: `return nil, "user.nickname_empty"`. Логи не меняем.
- **HTTP-эндпоинты** (`main/rest/http/routers/**/endpoints/*.lua`, `game/rest/http/routers/auth/endpoints/*.lua`): в начале хендлера `local t = i18n.translator(i18n.locale(req))`; инлайновые сообщения → ключи; ответ с ошибкой отдаёт и код, и перевод: `res:status(400):json({ code = key, message = t(key) })`. Поле `code` нужно, чтобы клиент матчил логику по коду, а не по тексту (сейчас `wehsockets.js` матчит подстроки — это сломается при смене языка).
- **WS** (`game/rest/ws/`): в `rest/http/routers/game/endpoints/connect.lua` при upgrade читаем `accept-language` → `ws.lang`; закрываем `handle_message.lua` и хендлеры в `rest/ws/handlers/messages/**`: ошибки `result.error = t(ws.lang, key)` (кэш пред-энкоженных ошибок в `handle_message` становится таблицей по языку). Close-причины в `connect.lua` → стабильные коды (`"auth_failed"`, `"session_replaced"` и т.п.), клиент переводит их у себя.

## Фронтенд (копии в `main/client` и `game/client`)

**1. `js/i18n/locales/ru.js`, `js/i18n/locales/en.js`** — plain-скрипты (как существующий `ui.js`): `window.I18N_LOCALES = window.I18N_LOCALES || {}; I18N_LOCALES.ru = { ... }`. Те же плоские ключи.

**2. `js/i18n/i18n.js`** — plain-скрипт, глобальный `window.i18n`:
- определение языка: `localStorage('lang')` → `navigator.language` → `'ru'`;
- `i18n.t(key, params)`, `i18n.setLang(lang)` (сохраняет + перерисовывает), `i18n.apply()` — обходит `[data-i18n]` (textContent), `[data-i18n-placeholder]`, `[data-i18n-title]`, `data-i18n-html`; при отсутствии ключа пишет warning в консоль и показывает ключ.

**3. HTML-страницы** (`main/client/*.html`, `game/client/index.html`, `game.html`): подключаем `locales/ru.js`, `locales/en.js`, `i18n.js` до остальных скриптов; `lang="ru"` → `lang` выставляется из i18n; весь русский текст размечается `data-i18n="ключ"` (кнопки, заголовки, плейсхолдеры, noscript, описания). Ресурсные названия/типы юнитов при выводе идут через `i18n.t('build.capital')` и т.п.

**4. JS-страницы** (`main/client/js/pages/*.js`, `game/client/js/pages/*.js`, `game/client/js/game/ui.js`): динамические строки → `i18n.t(...)`, вызов `i18n.apply()` при старте страницы; матчинг ошибок в `game/client/js/game/wehsockets.js` и `pages/index.js` переводится с подстрок на `code`/стабильные коды close-причин.

**5. Переключатель языка** — компактный `<select class="lang-switch">` в шапке страниц (menu.html, game.html и страницы авторизации), `onchange → i18n.setLang + location.reload()`, минимальный CSS.

## Порядок работ

1. `libs/i18n.lua` + `locales/` в main и game.
2. Миграция бэкенда main: сервисы → ключи, эндпоинты → `t` + `code`.
3. Миграция бэкенда game: то же + WS-слой.
4. Фронт: i18n.js + локали в обоих клиентах, разметка HTML, JS-страницы, переключатель.
5. `.env.example` (+ `.env`, если есть): `I18N_DEFAULT_LOCALE=ru`.

## Проверка

- Одноразовый node-скрипт (в temp, не в репозитории): парность ключей ru/en во всех 4 словарях бэка и 2 парах фронта; проверка, что все `data-i18n` ключи в HTML и все возвращаемые сервисами ключи существуют в словарях.
- Проверка синтаксиса Lua-файлов (luajit/lua, если доступен; иначе аккуратный ревью — рантайм lunet под Linux).
- Если сервисы удастся запустить локально — прогон логина/регистрации с разными `Accept-Language` и проверка `code`/`message` в ответах; иначе проверка фронтенда открытием страниц через статический сервер и browser-skill (переключение языка, отсутствие незаполненных `data-i18n`).