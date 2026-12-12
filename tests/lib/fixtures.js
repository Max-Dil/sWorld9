// tests/lib/fixtures.js
import { readFileSync } from "node:fs";
import { randomBytes } from "node:crypto";
import { request as httpRequest } from "node:http";
import { join } from "node:path";
import { logsDir, mainBaseUrl, gameBaseUrl, secrets, ports } from "../infra/env.js";
import { createHttpClient, TEST_UA } from "./http.js";
import { GameConnection } from "./ws.js";
import { assertOk, assertEqual, assertStatus, assertCode, assertHasField, assertWsError } from "./assert.js";
import { postgresExec, postgresUpdate } from "./db.js";

let counter = 0;

export const uniqueName = (prefix) => {
    counter += 1;
    const stamp = Date.now().toString(36);
    const suffix = `${stamp}${counter}`.slice(-10);
    const name = `${prefix}_${suffix}`;
    return name.slice(0, 20);
};

export const captchaHeaders = () => ({
    "x-captcha-token": "test-captcha-token",
    "x-captcha-signature": "test-captcha-signature"
});

export function createMainClient() {
    return createHttpClient(mainBaseUrl);
}

export function createGameClient() {
    return createHttpClient(gameBaseUrl);
}

export async function registerUser(mainClient, { username, password } = {}) {
    const name = username || uniqueName("tester");
    const pass = password || `Pass${name}12345`;
    const response = await mainClient.post("/auth/register", { username: name, password: pass, age_confirmed: true, captcha_telemetry: true }, { headers: captchaHeaders() });
    assertStatus(response, 200, `регистрация ${name}`);
    return { username: name, password: pass };
}

export async function loginUser(mainClient, { username, password }) {
    const response = await mainClient.post("/auth/login", { identifier: username, password }, { headers: captchaHeaders() });
    assertStatus(response, 200, `вход ${username}`);
    assertHasField(response.body, "token", `вход ${username}`);
    return response.body.token;
}

export async function createGuest(mainClient) {
    const response = await mainClient.post("/auth/guest", { age_confirmed: true });
    assertStatus(response, 200, "гостевая сессия");
    assertHasField(response.body, "token", "гостевая сессия");
    return response.body.token;
}

export async function createMainUser(mainClient = createMainClient(), credentials) {
    const creds = credentials || await registerUser(mainClient);
    const mainToken = await loginUser(mainClient, creds);
    return { mainClient, credentials: creds, mainToken };
}

const adminCookies = new Map();

export async function issueAdminKey(mainClient, token) {
    const response = await mainClient.post("/auth/admin/key", { admin_key: secrets.admin }, { headers: mainClient.bearer(token) });
    assertStatus(response, 200, "выдача ключа администратора");
    const cookie = mainClient.cookieHeader;
    if (cookie) adminCookies.set(token, cookie);
    return cookie;
}

export async function loginAdmin(mainClient, credentials) {
    const response = await mainClient.post("/auth/login", {
        identifier: credentials.username,
        password: credentials.password,
        admin_key: secrets.admin
    }, { headers: captchaHeaders() });
    assertStatus(response, 200, `вход администратора ${credentials.username}`);
    assertHasField(response.body, "token", `вход администратора ${credentials.username}`);
    await issueAdminKey(mainClient, response.body.token);
    return response.body.token;
}

export async function createMainAdmin() {
    const mainClient = createMainClient();
    const credentials = await registerUser(mainClient);
    await setMainAdminFlag(credentials.username);
    const mainToken = await loginAdmin(mainClient, credentials);
    return { mainClient, credentials, mainToken };
}

export async function exchangeCodeForToken(gameClient, mainClient, mainToken) {
    const codeResponse = await mainClient.get("/server/connect", { headers: mainClient.bearer(mainToken) });
    assertStatus(codeResponse, 200, "получение кода авторизации");
    assertHasField(codeResponse.body, "code", "получение кода авторизации");
    const connectResponse = await gameClient.get(`/auth/connect/${codeResponse.body.code}`);
    assertStatus(connectResponse, 200, "обмен кода на сессию game");
    assertHasField(connectResponse.body, "token", "обмен кода на сессию game");
    return { token: connectResponse.body.token, user: connectResponse.body.user };
}

export async function connectGameWs(token, extraHeaders = {}) {
    return new GameConnection().open(token, 15000, extraHeaders);
}

export async function createFullUser({ spawn = false } = {}) {
    const mainClient = createMainClient();
    const credentials = await registerUser(mainClient);
    const mainToken = await loginUser(mainClient, credentials);
    const gameClient = createGameClient();
    const { token, user } = await exchangeCodeForToken(gameClient, mainClient, mainToken);
    const connection = await connectGameWs(token);
    if (spawn) {
        const response = await connection.request("user_spawn", { language: "en" });
        return { mainClient, gameClient, credentials, mainToken, token, user, connection, spawnResponse: response };
    }
    return { mainClient, gameClient, credentials, mainToken, token, user, connection };
}

export async function finishUser(context) {
    if (context.connection) await context.connection.close();
    context.mainClient = null;
    context.gameClient = null;
}

const usedIps = new Set();

export const uniqueIp = () => {
    let ip;
    do {
        const octets = randomBytes(3);
        ip = `10.${octets[0]}.${octets[1]}.${octets[2]}`;
    } while (usedIps.has(ip));
    usedIps.add(ip);
    return ip;
};

export const uniqueEmail = () => `${uniqueName("mail")}@example.com`;

export const adminHeaders = (token) => {
    const headers = { authorization: `Bearer ${token}` };
    const cookie = adminCookies.get(token);
    if (cookie) headers.cookie = cookie;
    return headers;
};

export async function setMainAdminFlag(username) {
    const updated = postgresUpdate(`UPDATE users SET is_admin = TRUE WHERE username = '${username}';`);
    assertEqual(updated, 1, `флаг администратора установлен для ${username}`);
}

export async function createAdminUser({ spawn = false } = {}) {
    const mainClient = createMainClient();
    const credentials = await registerUser(mainClient);
    await setMainAdminFlag(credentials.username);
    const response = await mainClient.post("/auth/login", {
        identifier: credentials.username,
        password: credentials.password,
        admin_key: secrets.admin
    }, { headers: captchaHeaders() });
    assertStatus(response, 200, `вход администратора ${credentials.username}`);
    assertHasField(response.body, "token", `вход администратора ${credentials.username}`);
    const mainToken = response.body.token;
    await issueAdminKey(mainClient, mainToken);
    const gameClient = createGameClient();
    const { token, user } = await exchangeCodeForToken(gameClient, mainClient, mainToken);
    const connection = await connectGameWs(token);
    let spawnResponse = null;
    if (spawn) spawnResponse = await connection.request("user_spawn", { language: "en" });
    return { mainClient, gameClient, credentials, mainToken, token, user, connection, spawnResponse };
}

let sharedAdmin = null;

export async function getAdmin() {
    if (sharedAdmin && !sharedAdmin.connection.closed) return sharedAdmin;
    if (sharedAdmin) await finishUser(sharedAdmin);
    sharedAdmin = await createAdminUser();
    return sharedAdmin;
}

export async function closeAdmin() {
    if (!sharedAdmin) return;
    const admin = sharedAdmin;
    sharedAdmin = null;
    await finishUser(admin);
}

export async function adminSql(admin, sql, label = "admin_sql_run") {
    const response = await admin.connection.request("admin_sql_run", { code: sql });
    assertOk(!response.error, `${label}: ${response.error}`);
    const data = response.data;
    assertOk(data && data.ok === true, `${label}: ошибка sql: ${data && data.error}`);
    return data;
}

export async function adminQuery(admin, sql, label = "admin_sql_run") {
    const data = await adminSql(admin, sql, label);
    return data.rows.map((row) => Object.fromEntries(data.columns.map((column, index) => [column, row[index]])));
}

export async function adminLua(admin, code, params = {}, label = "admin_lua_run") {
    const response = await admin.connection.request("admin_lua_run", { code, params });
    assertOk(!response.error, `${label}: ${response.error}`);
    assertOk(response.data && response.data.ok === true, `${label}: ${response.data && response.data.error}`);
    return response.data;
}

export async function adminLuaJson(admin, code, params = {}, label = "admin_lua_run") {
    const data = await adminLua(admin, code, params, label);
    assertOk(data.output.length === 1, `${label}: ожидается одна строка вывода, факт ${data.output.length}`);
    return JSON.parse(data.output[0]);
}

const USER_COLUMNS = [
    "telegram", "tg_chat_id", "is_admin", "is_premium", "premium_until", "username", "creation_cost", "color",
    "capital_X", "capital_Y", "money", "limit_money", "energy", "wood", "stone", "iron", "gold",
    "limit_resources", "military", "limit_military", "count_cells", "ideology", "count_squads",
    "limit_squads", "captured_territories", "value", "count_unit", "count_tank", "count_artillery",
    "count_nuclear_artillery", "count_build_capital", "count_build_logger", "count_build_quarry",
    "count_build_metallurgical", "count_build_gold", "count_build_bank", "count_build_warehouse",
    "count_build_housing", "count_build_fortress", "count_build_barracks", "count_build_tank",
    "count_build_gunner", "cell_remove_at", "protect_until", "last_active_at", "tutorial", "tutorial_step"
];

const CELL_COLUMNS = [
    "user_id", "invader_id", "army_id", "x", "y", "wood", "stone", "iron", "gold",
    "build_type", "build_level", "army_type", "army_count", "build_timer", "unit_timer"
];

const sqlValue = (value) => {
    if (value === null || value === undefined) return "NULL";
    if (typeof value === "number") {
        assertOk(Number.isFinite(value), `числовое значение конечно: ${value}`);
        return String(value);
    }
    if (typeof value === "boolean") return value ? "1" : "0";
    return `'${String(value).replaceAll("'", "''")}'`;
};

const sqlAssigns = (columns, table, state) => {
    const assigns = Object.entries(state).map(([column, value]) => {
        assertOk(columns.includes(column), `недопустимая колонка ${table}: ${column}`);
        return `${column} = ${sqlValue(value)}`;
    });
    assertOk(assigns.length > 0, `пустое состояние ${table}`);
    return assigns.join(", ");
};

export async function setUserState(admin, userId, state) {
    const id = Number(userId);
    assertOk(Number.isInteger(id) && id > 0, `user_id положительное целое: ${userId}`);
    const data = await adminSql(admin, `UPDATE users SET ${sqlAssigns(USER_COLUMNS, "users", state)} WHERE id = ${id};`, "setUserState");
    assertEqual(data.changes, 1, `setUserState: обновлён пользователь ${id}`);
    return data;
}

export async function createRichUser(state) {
    const admin = await getAdmin();
    const context = await createFullUser({ spawn: true });
    try {
        await setUserState(admin, context.user.id, state);
    } catch (err) {
        await finishUser(context);
        throw err;
    }
    return context;
}

export async function setCellState(admin, x, y, state) {
    const data = await adminSql(admin, `UPDATE cells SET ${sqlAssigns(CELL_COLUMNS, "cells", state)} WHERE x = ${Number(x)} AND y = ${Number(y)};`, "setCellState");
    assertEqual(data.changes, 1, `setCellState: обновлена клетка ${x}:${y}`);
    return data;
}

export async function userCells(admin, userId) {
    return adminQuery(admin, `SELECT x, y, user_id, invader_id, army_id, build_type, build_level, army_type, army_count, build_timer, unit_timer, wood, stone, iron, gold FROM cells WHERE user_id = ${Number(userId)} ORDER BY y, x;`, "userCells");
}

export async function spawnCells(admin, userId) {
    const cells = await userCells(admin, userId);
    const capital = cells.find((cell) => cell.build_type === 0);
    assertOk(capital !== undefined, `столица игрока ${userId} найдена`);
    return { capital, free: cells.filter((cell) => cell.build_type === "NULL") };
}

export async function findCell(admin, x, y) {
    const rows = await adminQuery(admin, `SELECT x, y, user_id, invader_id, army_id, build_type, build_level, army_type, army_count, build_timer, unit_timer, wood, stone, iron, gold FROM cells WHERE x = ${Number(x)} AND y = ${Number(y)};`, "findCell");
    return rows[0] || null;
}

export async function clearTimers(admin, cell) {
    return setCellState(admin, cell.x, cell.y, { build_timer: null, unit_timer: null });
}

export async function moveCell(admin, from, to) {
    assertOk(await findCell(admin, to.x, to.y) === null, `клетка ${to.x}:${to.y} свободна для переноса`);
    return setCellState(admin, from.x, from.y, { x: to.x, y: to.y });
}

export async function freeSlotNear(admin, cell) {
    for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
        const x = Number(cell.x) + dx;
        const y = Number(cell.y) + dy;
        if ((await findCell(admin, x, y)) === null) return { x, y };
    }
    throw new Error(`нет свободной соседней клетки у ${cell.x}:${cell.y}`);
}

const UNIT_COUNTERS = ["count_unit", "count_tank", "count_artillery", "count_nuclear_artillery"];
const UNIT_SPACE = [1, 6, 10, 100];

export async function placeArmyNear(admin, owner, target, armyType, armyCount) {
    const { free } = await spawnCells(admin, owner.user.id);
    const source = free.find((cell) => cell.army_type === "NULL");
    assertOk(source !== undefined, `у игрока ${owner.user.id} есть клетка без армии`);
    const slot = await freeSlotNear(admin, target);
    await moveCell(admin, source, slot);
    await setArmy(admin, slot, owner.user.id, armyType, armyCount);
    return slot;
}

export async function setArmy(admin, cell, ownerId, armyType, armyCount) {
    const current = await findCell(admin, cell.x, cell.y);
    assertOk(current !== null, `клетка ${cell.x}:${cell.y} существует`);
    if (current.army_type !== "NULL" && Number(current.army_count) > 0) {
        const type = Number(current.army_type);
        const count = Number(current.army_count);
        await adminSql(admin, `UPDATE users SET ${UNIT_COUNTERS[type]} = MAX(${UNIT_COUNTERS[type]} - ${count}, 0), military = MAX(military - ${count * UNIT_SPACE[type]}, 0), count_squads = MAX(count_squads - 1, 0) WHERE id = ${Number(current.army_id)};`, "setArmy");
    }
    if (ownerId === null) {
        await setCellState(admin, cell.x, cell.y, { army_id: null, army_type: null, army_count: null, unit_timer: null });
        return;
    }
    await setCellState(admin, cell.x, cell.y, { army_id: ownerId, army_type: armyType, army_count: armyCount, unit_timer: null });
    await adminSql(admin, `UPDATE users SET ${UNIT_COUNTERS[armyType]} = ${UNIT_COUNTERS[armyType]} + ${Number(armyCount)}, military = military + ${Number(armyCount) * UNIT_SPACE[armyType]}, count_squads = count_squads + 1 WHERE id = ${Number(ownerId)};`, "setArmy");
}

export async function getState(connection, label = "user_get_data") {
    const response = await connection.request("user_get_data");
    assertOk(!response.error, `${label}: ${response.error}`);
    return response.data;
}

export async function requestOk(connection, type, payload = {}, label = type) {
    const response = await connection.request(type, payload);
    assertOk(!response.error, `${label}: ${type}: ${response.error}`);
    return response.data;
}

export async function expectWsError(connection, type, payload, code, label) {
    const response = await connection.request(type, payload);
    assertWsError(response, code, label);
    return response;
}

export async function takeEvent(connection, type, timeoutMs = 5000) {
    const event = await connection.waitEvent(type, timeoutMs);
    const index = connection.events.indexOf(event);
    if (index >= 0) connection.events.splice(index, 1);
    return event;
}

export function readStubEmails() {
    let text;
    try {
        text = readFileSync(join(logsDir, "email_stub.log"), "utf8");
    } catch {
        return [];
    }
    const emails = [];
    for (const line of text.split("\n")) {
        const start = line.indexOf("{");
        if (start === -1) continue;
        try {
            emails.push(JSON.parse(line.slice(start)));
        } catch {}
    }
    return emails;
}

export function findStubEmail(predicate) {
    const emails = readStubEmails();
    for (let index = emails.length - 1; index >= 0; index -= 1) {
        if (predicate(emails[index])) return emails[index];
    }
    return null;
}

export function readStubTelegram() {
    let text;
    try {
        text = readFileSync(join(logsDir, "telegram_stub.log"), "utf8");
    } catch {
        return [];
    }
    const messages = [];
    for (const line of text.split("\n")) {
        const start = line.indexOf("{");
        if (start === -1) continue;
        try {
            messages.push(JSON.parse(line.slice(start)));
        } catch {}
    }
    return messages;
}

export function findStubTelegram(predicate) {
    const messages = readStubTelegram();
    for (let index = messages.length - 1; index >= 0; index -= 1) {
        if (predicate(messages[index])) return messages[index];
    }
    return null;
}

export async function waitStubTelegram(predicate, timeoutMs = 10000, label = "telegram") {
    const started = Date.now();
    let last = null;
    while (Date.now() - started < timeoutMs) {
        last = findStubTelegram(predicate);
        if (last !== null) return last;
        await new Promise((resolve) => setTimeout(resolve, 100));
    }
    throw new Error(`${label}: сообщение не пришло в стаб telegram за ${timeoutMs} мс`);
}

export function extractCode(message, pattern) {
    const match = pattern.exec(message);
    assertOk(match !== null, `код не найден в письме: ${message}`);
    return match[1];
}

export async function requestBindCode(mainClient, token, email) {
    const request = await mainClient.post("/user/email/bind", { email }, { headers: { ...mainClient.bearer(token), ...captchaHeaders() } });
    assertStatus(request, 200, `запрос кода привязки ${email}`);
    assertCode(request, "email.code_sent", `запрос кода привязки ${email}`);
    const mail = findStubEmail((item) => item.recipient_email === String(email).trim().toLowerCase() && item.subject === "Привязка почты sWorld");
    assertOk(mail !== null, `письмо с кодом привязки отправлено на ${email}`);
    return extractCode(mail.message, /Код подтверждения привязки почты:\s*(\d+)/);
}

export async function bindEmail(mainClient, token, email = uniqueEmail()) {
    const headers = { ...mainClient.bearer(token), ...captchaHeaders() };
    const code = await requestBindCode(mainClient, token, email);
    const confirmed = await mainClient.post("/user/email/bind/confirm", { code }, { headers });
    assertStatus(confirmed, 200, "подтверждение привязки");
    return { email, code, confirmed };
}

export async function requestPasswordReset(mainClient, identifier, email, ip) {
    const request = await mainClient.post("/auth/password/reset/request", { identifier }, { headers: { "x-real-ip": ip, ...captchaHeaders() } });
    assertStatus(request, 200, "запрос сброса пароля");
    const mail = findStubEmail((item) => item.recipient_email === email && item.subject === "Сброс пароля sWorld");
    assertOk(mail !== null, `письмо с кодом сброса отправлено на ${email}`);
    return extractCode(mail.message, /Код для сброса пароля:\s*([A-Z0-9]+)/);
}

const browserHeaders = {
    "user-agent": TEST_UA,
    accept: "application/json",
    "content-type": "application/json",
    connection: "close"
};

export async function fetchRaw(baseUrl, method, path, rawBody, headers = {}) {
    const response = await fetch(baseUrl + path, {
        method,
        headers: { ...browserHeaders, ...headers },
        body: rawBody === undefined ? undefined : String(rawBody),
        signal: AbortSignal.timeout(15000)
    });
    const text = await response.text();
    let body = null;
    if (text !== "") {
        try {
            body = JSON.parse(text);
        } catch {
            body = text;
        }
    }
    return { status: response.status, body, text, headers: response.headers };
}

export function requestRawPath(baseUrl, rawPath, headers = {}) {
    return new Promise((resolve, reject) => {
        const url = new URL(baseUrl);
        const req = httpRequest({
            host: url.hostname,
            port: url.port,
            path: rawPath,
            method: "GET",
            headers: { "user-agent": browserHeaders["user-agent"], accept: "*/*", ...headers }
        }, (response) => {
            const chunks = [];
            response.on("data", (chunk) => chunks.push(chunk));
            response.on("end", () => resolve({ status: response.statusCode, headers: response.headers, text: Buffer.concat(chunks).toString("utf8") }));
        });
        req.on("error", reject);
        req.end();
    });
}

export async function ensureMainServer(admin) {
    const response = await admin.mainClient.get("/admin/servers", { headers: adminHeaders(admin.mainToken) });
    assertStatus(response, 200, "список серверов");
    if (!response.body.some((server) => server.id === 1)) {
        postgresExec(`INSERT INTO servers (id, mode, name, host, port) OVERRIDING SYSTEM VALUE VALUES (1, 'local', 'sworld test', '127.0.0.1', ${ports.gameHttp}) ON CONFLICT (id) DO NOTHING;`);
        const updated = await fetchRaw(mainBaseUrl, "PUT", "/admin/servers/1", JSON.stringify({ name: "sworld test" }), adminHeaders(admin.mainToken));
        assertStatus(updated, 200, "обновление сервера 1 после вставки");
    }
    const list = await admin.mainClient.get("/server/all");
    assertStatus(list, 200, "публичный список серверов");
    assertOk(Array.isArray(list.body) && list.body.some((server) => server.id === 1), "сервер с id 1 присутствует в списке");
}