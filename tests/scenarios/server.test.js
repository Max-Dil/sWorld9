// tests/scenarios/server.test.js
import { test } from "node:test";
import { createMainClient, createMainUser, createMainAdmin, createGuest, fetchRaw, adminHeaders, uniqueName } from "../lib/fixtures.js";
import { assertStatus, assertCode, assertEqual, assertOk } from "../lib/assert.js";
import { mainBaseUrl, secrets } from "../infra/env.js";

const internal = { "x-internal-token": secrets.internal };
const report = (body, headers = internal) => fetchRaw(mainBaseUrl, "POST", "/internal/liders/report", JSON.stringify(body), headers);
const player = (id, value, captured = 0) => ({ player_id: id, value, captured_territories: captured, updated_at: "2026-12-04T12:00:00Z" });

test("server: код авторизации для game", async () => {
    const anonymous = createMainClient();
    const noAuth = await anonymous.get("/server/connect");
    assertStatus(noAuth, 401, "код без авторизации");
    assertCode(noAuth, "common.not_authorized", "код без авторизации");
    const fake = await anonymous.get("/server/connect", { headers: anonymous.bearer("a".repeat(43)) });
    assertStatus(fake, 401, "код с неизвестным токеном");
    const user = await createMainUser();
    const issued = await user.mainClient.get("/server/connect", { headers: user.mainClient.bearer(user.mainToken) });
    assertStatus(issued, 200, "выдача кода авторизации");
    assertEqual(issued.body.code.length, 36, "код авторизации — uuid");
    const exchanged = await anonymous.get(`/server/auth/${issued.body.code}`);
    assertStatus(exchanged, 200, "обмен кода в main");
    assertEqual(exchanged.body.token, user.mainToken, "обмен возвращает токен сессии main");
    const reused = await anonymous.get(`/server/auth/${issued.body.code}`);
    assertStatus(reused, 401, "повторный обмен кода");
    assertCode(reused, "server.code_not_found", "повторный обмен кода");
});

test("server: некорректный код авторизации в main", async () => {
    const anonymous = createMainClient();
    const unknown = await anonymous.get("/server/auth/unknowncode123");
    assertStatus(unknown, 401, "неизвестный код");
    assertCode(unknown, "server.code_not_found", "неизвестный код");
    const symbols = await anonymous.get("/server/auth/bad!code");
    assertStatus(symbols, 401, "код с недопустимыми символами");
    assertCode(symbols, "server.code_invalid", "код с недопустимыми символами");
    const long = await anonymous.get(`/server/auth/${"a".repeat(65)}`);
    assertStatus(long, 400, "код длиннее 64 символов");
    assertCode(long, "auth.invalid_code", "код длиннее 64 символов");
});

test("server: гостевой код авторизации", async () => {
    const mainClient = createMainClient();
    const guestToken = await createGuest(mainClient);
    const issued = await mainClient.get("/server/connect", { headers: mainClient.bearer(guestToken) });
    assertStatus(issued, 200, "выдача гостевого кода");
    const exchanged = await createMainClient().get(`/server/auth/${issued.body.code}`);
    assertStatus(exchanged, 200, "обмен гостевого кода");
    assertEqual(exchanged.body.token, guestToken, "обмен возвращает гостевый токен");
});

test("server: продолжение игры на последнем сервере", async () => {
    const admin = await createMainAdmin();
    const headers = adminHeaders(admin.mainToken);
    const created = await admin.mainClient.post("/admin/servers", { mode: "local", name: uniqueName("resume"), host: "127.0.0.1", port: 18082 }, { headers });
    assertStatus(created, 200, "создание сервера для продолжения");
    const serverId = created.body.server.id;
    try {
        const user = await createMainUser();
        const bearer = user.mainClient.bearer(user.mainToken);
        const empty = await user.mainClient.get("/server/resume", { headers: bearer });
        assertStatus(empty, 200, "нет сохранённого сервера");
        assertOk(!empty.body.server, "сервер для продолжения не сохранён");
        const issued = await user.mainClient.get(`/server/connect?server_id=${serverId}`, { headers: bearer });
        assertStatus(issued, 200, "выдача кода для сервера продолжения");
        const exchanged = await createMainClient().get(`/server/auth/${issued.body.code}`);
        assertStatus(exchanged, 200, "обмен кода для сохранения сервера");
        const resume = await user.mainClient.get("/server/resume", { headers: bearer });
        assertStatus(resume, 200, "получение сервера для продолжения");
        assertEqual(resume.body.server.id, serverId, "сервер для продолжения совпадает");
        const exited = await user.mainClient.post("/server/exit", undefined, { headers: bearer });
        assertStatus(exited, 200, "выход из игры");
        const afterExit = await user.mainClient.get("/server/resume", { headers: bearer });
        assertStatus(afterExit, 401, "сессия завершена после выхода");
        assertCode(afterExit, "common.not_authorized", "сессия завершена после выхода");
    } finally {
        const removed = await fetchRaw(mainBaseUrl, "DELETE", `/admin/servers/${serverId}`, undefined, headers);
        assertStatus(removed, 200, "удаление сервера для продолжения");
    }
});

test("server: премиум сервер закрыт для обычных игроков", async () => {
    const admin = await createMainAdmin();
    const headers = adminHeaders(admin.mainToken);
    const created = await admin.mainClient.post("/admin/servers", { mode: "local", name: uniqueName("prem"), host: "127.0.0.1", port: 18082, is_premium: true }, { headers });
    assertStatus(created, 200, "создание премиум сервера");
    const serverId = created.body.server.id;
    try {
        const user = await createMainUser();
        const bearer = user.mainClient.bearer(user.mainToken);
        const denied = await user.mainClient.get(`/server/connect?server_id=${serverId}`, { headers: bearer });
        assertStatus(denied, 403, "код для премиум сервера без премиума");
        assertCode(denied, "server.premium_required", "код для премиум сервера без премиума");
        const profile = await user.mainClient.get("/user/profile", { headers: bearer });
        const granted = await fetchRaw(mainBaseUrl, "PUT", `/admin/users/${profile.body.id}`, JSON.stringify({ is_premium: true, premium_months: 1 }), headers);
        assertStatus(granted, 200, "выдача премиума игроку");
        const allowed = await user.mainClient.get(`/server/connect?server_id=${serverId}`, { headers: bearer });
        assertStatus(allowed, 200, "код для премиум сервера с премиумом");
        assertEqual(allowed.body.code.length, 36, "код авторизации для премиум сервера");
        const invalidId = await user.mainClient.get("/server/connect?server_id=abc", { headers: bearer });
        assertStatus(invalidId, 400, "код с не числовым server_id");
        assertCode(invalidId, "server.server_id_invalid", "код с не числовым server_id");
        const missing = await user.mainClient.get("/server/connect?server_id=999999999", { headers: bearer });
        assertStatus(missing, 400, "код для несуществующего сервера");
        assertCode(missing, "server.not_found", "код для несуществующего сервера");
    } finally {
        const removed = await fetchRaw(mainBaseUrl, "DELETE", `/admin/servers/${serverId}`, undefined, headers);
        assertStatus(removed, 200, "удаление премиум сервера");
    }
});

test("server: внутренние данные сервера отдаются только с секретом", async () => {
    const admin = await createMainAdmin();
    const created = await admin.mainClient.post("/admin/servers", { mode: "local", name: uniqueName("info"), host: "127.0.0.1", port: 18082, is_premium: true }, { headers: adminHeaders(admin.mainToken) });
    assertStatus(created, 200, "создание сервера для внутреннего запроса");
    const serverId = created.body.server.id;
    try {
        const noToken = await fetchRaw(mainBaseUrl, "GET", `/internal/server/${serverId}`);
        assertStatus(noToken, 401, "внутренние данные без токена");
        assertCode(noToken, "common.not_authorized", "внутренние данные без токена");
        const wrongToken = await fetchRaw(mainBaseUrl, "GET", `/internal/server/${serverId}`, undefined, { "x-internal-token": "wrong-secret" });
        assertStatus(wrongToken, 401, "внутренние данные с неверным токеном");
        assertCode(wrongToken, "common.not_authorized", "внутренние данные с неверным токеном");
        const info = await fetchRaw(mainBaseUrl, "GET", `/internal/server/${serverId}`, undefined, internal);
        assertStatus(info, 200, "внутренние данные сервера");
        assertEqual(info.body.id, serverId, "id сервера во внутреннем ответе");
        assertEqual(info.body.is_premium, true, "премиум во внутреннем ответе");
        const unknown = await fetchRaw(mainBaseUrl, "GET", "/internal/server/999999999", undefined, internal);
        assertStatus(unknown, 404, "внутренние данные несуществующего сервера");
        assertCode(unknown, "server.not_found", "внутренние данные несуществующего сервера");
        const invalid = await fetchRaw(mainBaseUrl, "GET", "/internal/server/abc", undefined, internal);
        assertStatus(invalid, 400, "внутренние данные с не числовым id");
        assertCode(invalid, "server.server_id_invalid", "внутренние данные с не числовым id");
    } finally {
        const removed = await fetchRaw(mainBaseUrl, "DELETE", `/admin/servers/${serverId}`, undefined, adminHeaders(admin.mainToken));
        assertStatus(removed, 200, "удаление сервера внутреннего запроса");
    }
});

test("server: рейтинг требует авторизацию и корректные параметры", async () => {
    const anonymous = createMainClient();
    const noAuth = await anonymous.get("/server/liders?server_id=1");
    assertStatus(noAuth, 401, "рейтинг без авторизации");
    assertCode(noAuth, "common.not_authorized", "рейтинг без авторизации");
    const user = await createMainUser();
    const get = (query) => user.mainClient.get(`/server/liders?${query}`, { headers: user.mainClient.bearer(user.mainToken) });
    for (const [query, code, label] of [
        ["", "liders.server_id_invalid", "рейтинг без server_id"],
        ["server_id=0", "liders.server_id_invalid", "рейтинг с server_id=0"],
        ["server_id=abc", "liders.server_id_invalid", "рейтинг с server_id не числом"],
        ["server_id=1000001", "liders.server_id_invalid", "рейтинг с слишком большим server_id"],
        ["server_id=1&limit=52", "liders.limit_invalid", "слишком большой limit"]
    ]) {
        const response = await get(query);
        assertStatus(response, 400, label);
        assertCode(response, code, label);
    }
    for (const [query, label] of [
        ["&offset=abc", "offset не числом"],
        ["&offset=1000001", "слишком большой offset"],
        ["&around_rank=abc", "around_rank не числом"],
        ["&around_rank=1000001", "слишком большой around_rank"],
        ["&limit=abc", "limit не числом"],
        ["&limit=0", "limit=0"]
    ]) {
        const response = await get(`server_id=1${query}`);
        assertStatus(response, 200, label);
        assertEqual(response.body.offset, 1, `${label}: применяется окно по умолчанию`);
        assertEqual(response.body.limit, 21, `${label}: limit по умолчанию`);
    }
    const maxLimit = await get("server_id=1&limit=51");
    assertStatus(maxLimit, 200, "предельный limit");
    assertEqual(maxLimit.body.limit, 51, "limit=51 допускается");
});

test("server: приём отчёта рейтинга от game", async () => {
    const admin = await createMainAdmin();
    const created = await admin.mainClient.post("/admin/servers", { mode: "local", name: uniqueName("srv"), host: "127.0.0.1", port: 18082 }, { headers: adminHeaders(admin.mainToken) });
    assertStatus(created, 200, "создание сервера для отчёта");
    const serverId = created.body.server.id;
    try {
        const user = await createMainUser();
        const profile = await user.mainClient.get("/user/profile", { headers: user.mainClient.bearer(user.mainToken) });
        const userId = profile.body.id;
        const noToken = await report({ server_id: serverId, players: [player(userId, 10)] }, {});
        assertStatus(noToken, 401, "отчёт без внутреннего токена");
        assertCode(noToken, "common.not_authorized", "отчёт без внутреннего токена");
        const wrongToken = await report({ server_id: serverId, players: [player(userId, 10)] }, { "x-internal-token": "wrong-secret" });
        assertStatus(wrongToken, 401, "отчёт с неверным внутренним токеном");
        assertCode(wrongToken, "common.not_authorized", "отчёт с неверным внутренним токеном");
        const noBody = await report(undefined);
        assertStatus(noBody, 400, "отчёт без тела");
        assertCode(noBody, "common.empty_body", "отчёт без тела");
        const broken = await fetchRaw(mainBaseUrl, "POST", "/internal/liders/report", "{\"server_id\":", internal);
        assertStatus(broken, 400, "отчёт с битым JSON");
        assertCode(broken, "common.empty_body", "отчёт с битым JSON");
        const cases = [
            [{}, "liders.server_id_invalid", "отчёт без server_id"],
            [{ server_id: 0, players: [player(userId, 10)] }, "liders.server_id_invalid", "отчёт с server_id=0"],
            [{ server_id: serverId, players: [] }, "liders.players_invalid", "отчёт с пустым списком"],
            [{ server_id: serverId, players: "none" }, "liders.players_invalid", "отчёт со списком не массивом"],
            [{ server_id: 999999, players: [player(userId, 10)] }, "liders.server_not_found", "отчёт для несуществующего сервера"],
            [{ server_id: serverId, players: [123] }, "liders.player_invalid", "строка игрока не объект"],
            [{ server_id: serverId, players: [player(0, 10)] }, "liders.player_invalid", "player_id равен нулю"],
            [{ server_id: serverId, players: [player(userId, -1)] }, "liders.player_invalid", "отрицательная ценность"],
            [{ server_id: serverId, players: [player(userId, 1.5)] }, "liders.player_invalid", "дробная ценность"],
            [{ server_id: serverId, players: [player(userId, 10, -2)] }, "liders.player_invalid", "отрицательные захваченные территории"],
            [{ server_id: serverId, players: [{ ...player(userId, 10), updated_at: "2026-12-04 12:00:00" }] }, "liders.player_invalid", "updated_at не в формате ISO"],
            [{ server_id: serverId, players: [{ ...player(userId, 10), updated_at: "2026-12-04T12:00:00" }] }, "liders.player_invalid", "короткий updated_at"],
            [{ server_id: serverId, players: [{ ...player(userId, 10), updated_at: 123 }] }, "liders.player_invalid", "updated_at не строка"]
        ];
        for (const [body, code, label] of cases) {
            const response = await report(body);
            assertStatus(response, 400, label);
            assertCode(response, code, label);
        }
        const accepted = await report({ server_id: serverId, players: [player(userId, 10, 3), player(userId + 1000000, 20)] });
        assertStatus(accepted, 200, "отчёт принят");
        assertEqual(accepted.body.updated, 2, "количество обновлённых игроков");
    } finally {
        const removed = await fetchRaw(mainBaseUrl, "DELETE", `/admin/servers/${serverId}`, undefined, adminHeaders(admin.mainToken));
        assertStatus(removed, 200, "удаление сервера для отчёта");
    }
});

test("server: доска рейтинга", async () => {
    const admin = await createMainAdmin();
    const created = await admin.mainClient.post("/admin/servers", { mode: "local", name: uniqueName("liders"), host: "127.0.0.1", port: 18082 }, { headers: adminHeaders(admin.mainToken) });
    assertStatus(created, 200, "создание сервера для рейтинга");
    const serverId = created.body.server.id;
    try {
        const first = await createMainUser();
        const second = await createMainUser();
        const third = await createMainUser();
        const outsider = await createMainUser();
        const ids = {};
        for (const [name, user] of [["first", first], ["second", second], ["third", third]]) {
            const profile = await user.mainClient.get("/user/profile", { headers: user.mainClient.bearer(user.mainToken) });
            ids[name] = profile.body.id;
        }
        const accepted = await report({ server_id: serverId, players: [player(ids.first, 300, 5), player(ids.second, 200, 2), player(ids.third, 300, 2)] });
        assertStatus(accepted, 200, "отчёт для доски");
        const board = async (user, query = "") => {
            const response = await user.mainClient.get(`/server/liders?server_id=${serverId}${query}`, { headers: user.mainClient.bearer(user.mainToken) });
            assertStatus(response, 200, "доска рейтинга");
            return response.body;
        };
        const top = await board(second);
        assertEqual(top.total, 3, "общее количество игроков");
        assertEqual(top.limit, 21, "лимит по умолчанию");
        assertEqual(top.offset, 1, "offset по умолчанию");
        assertEqual(top.players.length, 3, "игроки на доске");
        const leaders = [ids.first, ids.third].sort((a, b) => a - b);
        assertEqual(top.players.map((item) => Number(item.player_id)).join(","), `${leaders[0]},${leaders[1]},${ids.second}`, "ценность по убыванию, при равенстве выше игрок с меньшим id");
        assertEqual(top.players.map((item) => item.rank).join(","), "1,2,3", "места на доске");
        assertEqual(top.players[0].username, leaders[0] === ids.first ? first.credentials.username : third.credentials.username, "username первого");
        assertEqual(Number(top.players[0].value), 300, "ценность первого");
        assertEqual(Number(top.players[0].captured_territories), 5, "захваченные территории первого");
        assertEqual(top.players[2].username, second.credentials.username, "username третьего");
        assertEqual(top.me.rank, 3, "своя позиция");
        assertEqual(Number(top.me.value), 200, "своя ценность");
        assertEqual(Number(top.me.captured_territories), 2, "свои захваченные территории");
        const outside = await board(outsider);
        assertOk(outside.me === null || outside.me === undefined, "игрок вне доски не имеет позиции");
        const fromSecond = await board(second, "&offset=2");
        assertEqual(fromSecond.offset, 2, "offset=2");
        assertEqual(fromSecond.players.length, 2, "игроков при offset=2");
        assertEqual(fromSecond.players[0].rank, 2, "первый игрок при offset=2");
        const one = await board(second, "&limit=1");
        assertEqual(one.limit, 1, "limit=1");
        assertEqual(one.players.length, 1, "игроков при limit=1");
        const around = await board(second, "&limit=2&around_rank=3");
        assertEqual(around.offset, 2, "окно вокруг третьего места");
        assertEqual(around.players.map((item) => item.rank).join(","), "2,3", "окно вокруг третьего места");
        const sameValue = await report({ server_id: serverId, players: [player(ids.second, 400)] });
        assertEqual(sameValue.body.updated, 1, "повторный отчёт обновляет ценность");
        const updated = await board(second);
        assertEqual(updated.me.rank, 1, "позиция после обновления");
        assertEqual(Number(updated.me.value), 400, "ценность после обновления");
        assertEqual(Number(updated.me.captured_territories), 0, "непереданные территории обнуляются");
    } finally {
        const removed = await fetchRaw(mainBaseUrl, "DELETE", `/admin/servers/${serverId}`, undefined, adminHeaders(admin.mainToken));
        assertStatus(removed, 200, "удаление сервера для рейтинга");
    }
});

test("server: доска рейтинга пустого сервера", async () => {
    const admin = await createMainAdmin();
    const created = await admin.mainClient.post("/admin/servers", { mode: "local", name: uniqueName("empty"), host: "127.0.0.1", port: 18082 }, { headers: adminHeaders(admin.mainToken) });
    assertStatus(created, 200, "создание пустого сервера");
    const serverId = created.body.server.id;
    try {
        const user = await createMainUser();
        const response = await user.mainClient.get(`/server/liders?server_id=${serverId}`, { headers: user.mainClient.bearer(user.mainToken) });
        assertStatus(response, 200, "доска пустого сервера");
        assertEqual(response.body.total, 0, "пустая доска");
        assertEqual(Object.keys(response.body.players).length, 0, "нет игроков");
        assertOk(response.body.me === null || response.body.me === undefined, "нет своей позиции");
    } finally {
        const removed = await fetchRaw(mainBaseUrl, "DELETE", `/admin/servers/${serverId}`, undefined, adminHeaders(admin.mainToken));
        assertStatus(removed, 200, "удаление пустого сервера");
    }
});