// tests/scenarios/http.test.js
import { test, after } from "node:test";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { createMainClient, createGameClient, createMainUser, createMainAdmin, createGuest, createFullUser, finishUser, getAdmin, closeAdmin, registerUser, loginUser, fetchRaw, requestRawPath } from "../lib/fixtures.js";
import { assertStatus, assertCode, assertEqual, assertOk } from "../lib/assert.js";
import { repoRoot, mainBaseUrl, gameBaseUrl } from "../infra/env.js";

after(async () => {
    await closeAdmin();
});

const clientFile = (service, path) => readFileSync(join(repoRoot, service, "client", ...path.split("/")), "utf8");

test("http: health main и game", async () => {
    const main = await createMainClient().get("/health");
    assertStatus(main, 200, "health main");
    assertEqual(main.body.status, "ok", "health main");
    const game = await createGameClient().get("/health");
    assertStatus(game, 200, "health game");
    assertEqual(game.body.status, "ok", "health game");
});

test("http: статика main отдаётся из каталога client", async () => {
    const client = createMainClient();
    const index = await client.get("/");
    assertStatus(index, 200, "главная страница");
    assertOk(index.headers.get("content-type").startsWith("text/html"), "content-type главной страницы");
    assertEqual(index.text, clientFile("main", "index.html"), "главная страница совпадает с файлом");
    const explicit = await client.get("/index.html");
    assertEqual(explicit.text, clientFile("main", "index.html"), "явный index.html");
    for (const path of ["/login.html", "/register.html", "/menu.html", "/developers.html"]) {
        const page = await client.get(path);
        assertStatus(page, 200, `страница ${path}`);
        assertEqual(page.text, clientFile("main", path.slice(1)), `страница ${path} совпадает с файлом`);
    }
    const script = await client.get("/js/pages/index.js");
    assertStatus(script, 200, "скрипт index.js");
    assertEqual(script.headers.get("content-type"), "application/javascript", "content-type скрипта");
    assertEqual(script.text, clientFile("main", "js/pages/index.js"), "скрипт совпадает с файлом");
    const style = await client.get("/css/pages/index.css");
    assertStatus(style, 200, "стиль index.css");
    assertEqual(style.headers.get("content-type"), "text/css", "content-type стиля");
    assertEqual(style.text, clientFile("main", "css/pages/index.css"), "стиль совпадает с файлом");
});

test("http: имя гостя не сохраняется и не мешает регистрации", async () => {
    const guestScript = clientFile("main", "js/pages/index.js");
    assertOk(!guestScript.includes("sessionStorage.setItem('username'"), "гость не сохраняет username в sessionStorage");
    assertOk(guestScript.includes("sessionStorage.removeItem('username')"), "старое имя гостя удаляется из sessionStorage");
    const registerScript = clientFile("main", "js/pages/register.js");
    assertOk(registerScript.includes("GUEST_USERNAME"), "форма регистрации знает имя гостя");
    assertOk(registerScript.includes("localStorage.removeItem(USERNAME_KEY)"), "форма регистрации удаляет старое имя гостя");
});

test("http: отсутствующие и запрещённые статические файлы", async () => {
    const client = createMainClient();
    for (const [path, label] of [["/nothing_here.js", "отсутствующий файл"], ["/nothing_here.xyz", "неизвестное расширение"], ["/nothing_here", "путь без расширения"], ["/deploy/.env", "конфигурация сервиса"]]) {
        const response = await client.get(path);
        assertStatus(response, 404, label);
    }
    const backslash = await requestRawPath(mainBaseUrl, "/..%5Cdeploy%5C.env");
    assertEqual(backslash.status, 403, "обход каталога через обратный слеш");
    const dots = await requestRawPath(mainBaseUrl, "/../deploy/.env");
    assertOk(dots.status === 403 || dots.status === 404, `обход каталога через .., статус: ${dots.status}`);
    assertOk(!dots.text.includes("POSTGRES_PASSWORD"), "обход каталога не отдаёт секреты");
    const encoded = await requestRawPath(mainBaseUrl, "/..%2Fdeploy%2F.env");
    assertOk(encoded.status === 403 || encoded.status === 404, `обход каталога через ..%2F, статус: ${encoded.status}`);
    assertOk(!encoded.text.includes("POSTGRES_PASSWORD"), "обход каталога через ..%2F не отдаёт секреты");
});

test("http: админ-статика main доступна только администратору", async () => {
    const admin = await createMainAdmin();
    const plain = await createMainUser();
    const guestToken = await createGuest(createMainClient());
    const anonymous = createMainClient();
    for (const path of ["/admin.html", "/js/pages/admin.js", "/css/pages/admin.css"]) {
        const noToken = await anonymous.get(path);
        assertStatus(noToken, 404, `${path} без токена`);
        const notAdmin = await plain.mainClient.get(path, { headers: plain.mainClient.bearer(plain.mainToken) });
        assertStatus(notAdmin, 404, `${path} с токеном обычного игрока`);
        const guest = await anonymous.get(path, { headers: anonymous.bearer(guestToken) });
        assertStatus(guest, 404, `${path} с гостевым токеном`);
        const byBearer = await anonymous.get(path, { headers: anonymous.bearer(admin.mainToken) });
        assertStatus(byBearer, 200, `${path} с токеном администратора`);
        const byCookie = await admin.mainClient.get(path);
        assertStatus(byCookie, 200, `${path} по cookie администратора`);
        assertEqual(byCookie.text, byBearer.text, `${path} одинаков по Bearer и cookie`);
    }
    const page = await anonymous.get("/admin.html", { headers: anonymous.bearer(admin.mainToken) });
    assertEqual(page.text, clientFile("main", "admin.html"), "admin.html совпадает с файлом");
    const fakeCookie = await anonymous.get("/admin.html", { headers: { cookie: `auth_token=${plain.mainToken}` } });
    assertStatus(fakeCookie, 404, "cookie с токеном обычного игрока");
});

test("http: статика game отдаётся из каталога client", async () => {
    const client = createGameClient();
    const index = await client.get("/");
    assertStatus(index, 200, "главная страница game");
    assertEqual(index.text, clientFile("game", "index.html"), "главная страница game совпадает с файлом");
    const game = await client.get("/game.html");
    assertStatus(game, 200, "страница game.html");
    assertEqual(game.text, clientFile("game", "game.html"), "game.html совпадает с файлом");
    const script = await client.get("/js/pages/game.js");
    assertStatus(script, 200, "скрипт game.js");
    assertEqual(script.text, clientFile("game", "js/pages/game.js"), "скрипт game.js совпадает с файлом");
    const missing = await client.get("/nothing_here.js");
    assertStatus(missing, 404, "отсутствующий файл game");
    const forbidden = await requestRawPath(gameBaseUrl, "/..%5Cdeploy%5C.env");
    assertEqual(forbidden.status, 403, "обход каталога в game");
});

test("http: админ-статика game доступна только администратору", async () => {
    const admin = await getAdmin();
    const plain = await createFullUser();
    try {
        const client = createGameClient();
        for (const path of ["/admin.html", "/admin-lua.html", "/admin-sql.html", "/admin-bots.html", "/js/pages/admin.js", "/css/pages/admin-bots.css"]) {
            const noToken = await client.get(path);
            assertStatus(noToken, 404, `${path} без токена`);
            const notAdmin = await client.get(path, { headers: client.bearer(plain.token) });
            assertStatus(notAdmin, 404, `${path} с токеном обычного игрока`);
            const allowed = await client.get(path, { headers: client.bearer(admin.token) });
            assertStatus(allowed, 200, `${path} с токеном администратора`);
        }
        const page = await client.get("/admin-lua.html", { headers: client.bearer(admin.token) });
        assertEqual(page.text, clientFile("game", "admin-lua.html"), "admin-lua.html совпадает с файлом");
    } finally {
        await finishUser(plain);
    }
});

test("http: количество игроков онлайн", async () => {
    const client = createGameClient();
    const before = await client.get("/game/online");
    assertStatus(before, 200, "онлайн до подключения");
    assertEqual(Number.isInteger(before.body.online), true, "онлайн — целое число");
    const context = await createFullUser();
    try {
        const during = await client.get("/game/online");
        assertStatus(during, 200, "онлайн после подключения");
        assertEqual(during.body.online >= before.body.online + 1, true, "онлайн вырос после подключения игрока");
    } finally {
        await finishUser(context);
    }
});

test("http: профиль game по токену", async () => {
    const client = createGameClient();
    const guestToken = await createGuest(createMainClient());
    const guest = await client.get("/auth/profile", { headers: client.bearer(guestToken) });
    assertStatus(guest, 200, "профиль гостя в game");
    assertEqual(guest.body.id, 0, "id гостя");
    assertEqual(guest.body.is_guest, true, "гостевой флаг");
    const basic = await client.get("/auth/profile", { headers: { authorization: "Basic abc" } });
    assertStatus(basic, 401, "заголовок авторизации без схемы Bearer");
    assertCode(basic, "common.not_authorized", "заголовок авторизации без схемы Bearer");
    const empty = await client.get("/auth/profile", { headers: { authorization: "Bearer " } });
    assertStatus(empty, 401, "пустой токен");
    const long = await client.get("/auth/profile", { headers: { authorization: `Bearer ${"a".repeat(44)}` } });
    assertStatus(long, 401, "токен длиннее 43 символов");
    assertCode(long, "common.not_authorized", "токен длиннее 43 символов");
    const unknown = await client.get("/auth/profile", { headers: { authorization: `Bearer ${"a".repeat(43)}` } });
    assertStatus(unknown, 401, "неизвестный токен");
    assertCode(unknown, "main.session_not_found", "неизвестный токен");
});

test("http: обмен кода авторизации между main и game", async () => {
    const mainClient = createMainClient();
    const gameClient = createGameClient();
    const credentials = await registerUser(mainClient);
    const mainToken = await loginUser(mainClient, credentials);
    const issued = await mainClient.get("/server/connect", { headers: mainClient.bearer(mainToken) });
    assertStatus(issued, 200, "выдача кода авторизации");
    assertEqual(issued.body.code.length, 36, "код авторизации — uuid");
    const exchanged = await gameClient.get(`/auth/connect/${issued.body.code}`);
    assertStatus(exchanged, 200, "обмен кода в game");
    assertEqual(exchanged.body.token, mainToken, "game возвращает токен сессии main");
    assertEqual(exchanged.body.user.id > 0, true, "профиль игрока в ответе");
    assertEqual(exchanged.body.user.username, credentials.username, "username в ответе");
    assertEqual(gameClient.cookie, `auth_token=${mainToken}`, "cookie auth_token после обмена");
    const reused = await gameClient.get(`/auth/connect/${issued.body.code}`);
    assertStatus(reused, 401, "повторное использование кода");
    assertCode(reused, "auth.code_not_found", "повторное использование кода");
});

test("http: некорректный код авторизации в game", async () => {
    const client = createGameClient();
    const long = await client.get(`/auth/connect/${"a".repeat(70)}`);
    assertStatus(long, 400, "код длиннее 64 символов");
    assertCode(long, "auth.invalid_code", "код длиннее 64 символов");
    for (const [code, expected, label] of [["unknowncode123", "auth.code_not_found", "неизвестный код"], ["bad!code", "auth.invalid_code", "код с недопустимыми символами"]]) {
        const response = await client.get(`/auth/connect/${code}`);
        assertStatus(response, 401, label);
        assertCode(response, expected, label);
    }
});

test("http: game/connect без websocket-запроса", async () => {
    const response = await createGameClient().get("/game/connect");
    assertStatus(response, 400, "обычный GET на ws-эндпоинт");
    assertOk(String(response.text).startsWith("Expected WebSocket"), "текст ошибки websocket-эндпоинта");
});

test("http: неизвестные маршруты и методы", async () => {
    const main = createMainClient();
    const game = createGameClient();
    assertStatus(await main.get("/unknown_route"), 404, "неизвестный маршрут main");
    assertStatus(await game.get("/unknown_route"), 404, "неизвестный маршрут game");
    assertStatus(await main.get("/auth/login"), 404, "GET на POST-маршрут");
    assertStatus(await main.post("/user/profile", {}), 404, "POST на GET-маршрут");
});

test("http: CORS preflight", async () => {
    const preflight = { "access-control-request-method": "POST", "access-control-request-headers": "content-type,authorization" };
    const allowed = await fetchRaw(mainBaseUrl, "OPTIONS", "/auth/login", undefined, { origin: "http://127.0.0.1:5500", ...preflight });
    assertEqual(allowed.status, 204, "preflight main");
    assertEqual(allowed.headers.get("access-control-allow-origin"), "http://127.0.0.1:5500", "разрешённый origin main");
    assertEqual(allowed.headers.get("access-control-allow-credentials"), "true", "credentials main");
    const denied = await fetchRaw(mainBaseUrl, "OPTIONS", "/auth/login", undefined, { origin: "http://evil.example", ...preflight });
    assertEqual(denied.status, 204, "preflight с чужим origin");
    assertEqual(denied.headers.get("access-control-allow-origin"), "null", "чужой origin main");
    const game = await fetchRaw(gameBaseUrl, "OPTIONS", "/auth/profile", undefined, { origin: "http://127.0.0.1:8080", "access-control-request-method": "GET" });
    assertEqual(game.status, 204, "preflight game");
    assertEqual(game.headers.get("access-control-allow-origin"), "http://127.0.0.1:8080", "разрешённый origin game");
    const gameDenied = await fetchRaw(gameBaseUrl, "OPTIONS", "/auth/profile", undefined, { origin: "http://evil.example", "access-control-request-method": "GET" });
    assertEqual(gameDenied.headers.get("access-control-allow-origin"), "null", "чужой origin game");
});

test("http: страницы политики, условий, robots и sitemap отдаются без редиректа", async () => {
    const client = createMainClient();
    const pages = [
        ["/privacy.html", "privacy.html"],
        ["/term.html", "term.html"]
    ];
    for (const [path, file] of pages) {
        const response = await client.get(path);
        assertStatus(response, 200, `страница ${path}`);
        assertEqual(response.text, clientFile("main", file), `страница ${path} совпадает с файлом`);
        assertOk(response.text.includes('<meta name="robots" content="index, follow">'), `${path} индексируется`);
        assertOk(response.text.includes("/term.html") && response.text.includes("/privacy.html"), `${path} ссылается на оба документа`);
    }

    const robots = await client.get("/robots.txt");
    assertStatus(robots, 200, "robots.txt");
    assertOk(robots.text.includes("Sitemap:"), "robots.txt содержит sitemap");
    assertOk(!/Disallow:\s*\/privacy\.html/.test(robots.text), "robots.txt не блокирует политику");
    assertOk(!/Disallow:\s*\/term\.html/.test(robots.text), "robots.txt не блокирует условия");

    const sitemap = await client.get("/sitemap.xml");
    assertStatus(sitemap, 200, "sitemap.xml");
    assertOk(sitemap.text.includes("/privacy.html"), "sitemap.xml содержит политику");
    assertOk(sitemap.text.includes("/term.html"), "sitemap.xml содержит условия");
});

test("http: ссылки на юридические документы есть в подвале страниц main", async () => {
    const client = createMainClient();
    for (const page of ["/", "/login.html", "/register.html"]) {
        const response = await client.get(page);
        assertStatus(response, 200, `страница ${page}`);
        assertOk(response.text.includes("privacy.html"), `${page} ссылается на политику`);
        assertOk(response.text.includes("term.html"), `${page} ссылается на условия`);
        assertOk(!response.text.includes("tearms.html"), `${page} не ссылается на tearms.html`);
    }
});