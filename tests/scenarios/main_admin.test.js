// tests/scenarios/main_admin.test.js
import { test } from "node:test";
import { createMainClient, createMainUser, createMainAdmin, registerUser, fetchRaw, adminHeaders, captchaHeaders, uniqueName } from "../lib/fixtures.js";
import { postgresUpdate } from "../lib/db.js";
import { assertStatus, assertCode, assertEqual, assertOk } from "../lib/assert.js";
import { mainBaseUrl, secrets } from "../infra/env.js";

const PASSWORD = "Password12345";
const localServer = () => ({ mode: "local", name: uniqueName("srv"), host: "127.0.0.1", port: 18082 });
const put = (path, body, headers) => fetchRaw(mainBaseUrl, "PUT", path, JSON.stringify(body), headers);
const remove = (path, headers) => fetchRaw(mainBaseUrl, "DELETE", path, undefined, headers);

test("main_admin: доступ к админке только с токеном администратора и ключом", async () => {
    const admin = await createMainAdmin();
    const plain = await createMainUser();
    const anonymous = createMainClient();
    for (const path of ["/admin/servers", "/admin/users"]) {
        const noAuth = await anonymous.get(path);
        assertStatus(noAuth, 401, `${path} без токена`);
        assertCode(noAuth, "common.not_authorized", `${path} без токена`);
        const notAdmin = await anonymous.get(path, { headers: adminHeaders(plain.mainToken) });
        assertStatus(notAdmin, 403, `${path} с токеном обычного игрока`);
        assertCode(notAdmin, "common.access_denied", `${path} с токеном обычного игрока`);
        const noKey = await anonymous.get(path, { headers: anonymous.bearer(admin.mainToken) });
        assertStatus(noKey, 401, `${path} без ключа`);
        assertCode(noKey, "admin.key_required", `${path} без ключа`);
        const wrongKey = await anonymous.get(path, { headers: { ...anonymous.bearer(admin.mainToken), cookie: "admin_key=wrong-admin-key" } });
        assertStatus(wrongKey, 403, `${path} с неверным ключом`);
        assertCode(wrongKey, "admin.key_invalid", `${path} с неверным ключом`);
        const headerKey = await anonymous.get(path, { headers: { ...anonymous.bearer(admin.mainToken), "x-admin-key": secrets.admin } });
        assertStatus(headerKey, 401, `${path} с ключом в заголовке вместо cookie`);
        assertCode(headerKey, "admin.key_required", `${path} с ключом в заголовке вместо cookie`);
        const allowed = await anonymous.get(path, { headers: adminHeaders(admin.mainToken) });
        assertStatus(allowed, 200, `${path} с токеном администратора и ключом`);
    }
    const stranger = await createMainUser();
    const strangerCreate = await stranger.mainClient.post("/admin/servers", localServer(), { headers: adminHeaders(stranger.mainToken) });
    assertStatus(strangerCreate, 403, "создание сервера обычным игроком");
    assertCode(strangerCreate, "common.access_denied", "создание сервера обычным игроком");
});

test("main_admin: создание локального сервера", async () => {
    const admin = await createMainAdmin();
    const headers = adminHeaders(admin.mainToken);
    const name = uniqueName("srv");
    const response = await admin.mainClient.post("/admin/servers", { ...localServer(), name: `  ${name}  ` }, { headers });
    assertStatus(response, 200, "создание сервера");
    const server = response.body.server;
    assertEqual(server.id > 0, true, "id сервера");
    assertEqual(server.mode, "local", "режим сервера");
    assertEqual(server.name, name, "имя сервера без пробелов по краям");
    assertOk(server.domain === null || server.domain === undefined, "у локального сервера нет домена");
    assertEqual(server.host, "127.0.0.1", "host сервера");
    assertEqual(server.port, 18082, "порт сервера");
    assertEqual(server.max_players, 5000, "максимум игроков по умолчанию");
    assertEqual(server.is_premium, false, "is_premium по умолчанию");
    assertOk(server.created_at !== undefined, "created_at сервера");
    const list = await admin.mainClient.get("/server/all");
    assertStatus(list, 200, "публичный список серверов");
    const listed = list.body.find((item) => item.id === server.id);
    assertOk(listed !== undefined, "сервер появился в публичном списке");
    assertEqual(listed.name, name, "имя сервера в списке");
    const removed = await remove(`/admin/servers/${server.id}`, headers);
    assertStatus(removed, 200, "удаление сервера");
});

test("main_admin: валидация при создании сервера", async () => {
    const admin = await createMainAdmin();
    const headers = adminHeaders(admin.mainToken);
    const valid = localServer();
    const cases = [
        [{}, "server.mode_invalid", "сервер без полей"],
        [{ ...valid, mode: "global" }, "server.mode_invalid", "неизвестный режим"],
        [{ ...valid, mode: 123 }, "server.mode_invalid", "режим не строка"],
        [{ ...valid, name: 123 }, "server.name_not_string", "имя не строка"],
        [{ ...valid, name: "" }, "server.name_length", "пустое имя"],
        [{ ...valid, name: "   " }, "server.name_length", "имя из пробелов"],
        [{ ...valid, name: "n".repeat(65) }, "server.name_length", "слишком длинное имя"],
        [{ ...valid, host: "" }, "server.host_invalid", "пустой host"],
        [{ ...valid, host: 123 }, "server.host_invalid", "host не строка"],
        [{ ...valid, port: 0 }, "server.port_invalid", "порт 0"],
        [{ ...valid, port: 70000 }, "server.port_invalid", "порт больше 65535"],
        [{ ...valid, port: "8080" }, "server.port_invalid", "порт строкой"],
        [{ ...valid, port: 8080.5 }, "server.port_invalid", "дробный порт"],
        [{ ...valid, mode: "public" }, "server.domain_required", "публичный сервер без домена"],
        [{ ...valid, mode: "public", domain: "bad domain!" }, "server.domain_invalid", "домен с недопустимыми символами"],
        [{ ...valid, mode: "public", domain: "" }, "server.domain_invalid", "пустой домен"],
        [{ ...valid, max_players: 0 }, "server.max_players_invalid", "max_players равен 0"],
        [{ ...valid, max_players: "10" }, "server.max_players_invalid", "max_players строкой"],
        [{ ...valid, is_premium: "yes" }, "server.is_premium_invalid", "is_premium не булев"]
    ];
    for (const [body, code, label] of cases) {
        const response = await admin.mainClient.post("/admin/servers", body, { headers });
        assertStatus(response, 400, label);
        assertCode(response, code, label);
    }
    const noBody = await admin.mainClient.post("/admin/servers", undefined, { headers });
    assertStatus(noBody, 400, "создание сервера без тела");
    assertCode(noBody, "common.empty_body", "создание сервера без тела");
    const broken = await fetchRaw(mainBaseUrl, "POST", "/admin/servers", "{\"mode\":", headers);
    assertStatus(broken, 400, "создание сервера с битым JSON");
    assertCode(broken, "common.empty_body", "создание сервера с битым JSON");
});

test("main_admin: публичный сервер с доменом", async () => {
    const admin = await createMainAdmin();
    const headers = adminHeaders(admin.mainToken);
    const domain = uniqueName("dom").replaceAll("_", "-");
    const response = await admin.mainClient.post("/admin/servers", { mode: "public", name: uniqueName("pub"), host: "sworld.example.com", port: 443, domain: `  ${domain}.Example.COM  `, max_players: 1000, is_premium: true }, { headers });
    assertStatus(response, 200, "создание публичного сервера");
    const server = response.body.server;
    try {
        assertEqual(server.mode, "public", "режим публичного сервера");
        assertEqual(server.domain, `${domain}.example.com`, "домен приводится к нижнему регистру");
        assertEqual(server.max_players, 1000, "max_players сервера");
        assertEqual(server.is_premium, true, "is_premium сервера");
        const duplicate = await admin.mainClient.post("/admin/servers", { mode: "public", name: uniqueName("dup"), host: "127.0.0.1", port: 80, domain: `${domain.toUpperCase()}.example.com` }, { headers });
        assertStatus(duplicate, 400, "повторный домен");
        assertCode(duplicate, "server.domain_taken", "повторный домен");
        const toLocal = await put(`/admin/servers/${server.id}`, { mode: "local" }, headers);
        assertStatus(toLocal, 200, "перевод сервера в локальный режим");
        assertOk(toLocal.body.server.domain === null || toLocal.body.server.domain === undefined, "у локального сервера домен очищается");
        const freed = await admin.mainClient.post("/admin/servers", { mode: "public", name: uniqueName("freed"), host: "127.0.0.1", port: 80, domain: `${domain}.example.com` }, { headers });
        assertStatus(freed, 200, "освободившийся домен можно использовать повторно");
        const freedRemoved = await remove(`/admin/servers/${freed.body.server.id}`, headers);
        assertStatus(freedRemoved, 200, "удаление сервера с освободившимся доменом");
    } finally {
        const removed = await remove(`/admin/servers/${server.id}`, headers);
        assertStatus(removed, 200, "удаление публичного сервера");
    }
});

test("main_admin: обновление сервера", async () => {
    const admin = await createMainAdmin();
    const headers = adminHeaders(admin.mainToken);
    const created = await admin.mainClient.post("/admin/servers", localServer(), { headers });
    assertStatus(created, 200, "создание сервера для обновления");
    const serverId = created.body.server.id;
    try {
        const updated = await put(`/admin/servers/${serverId}`, { name: "renamed server", port: 18083, max_players: 100, is_premium: true }, headers);
        assertStatus(updated, 200, "обновление сервера");
        assertEqual(updated.body.server.id, serverId, "id сервера сохраняется");
        assertEqual(updated.body.server.name, "renamed server", "новое имя");
        assertEqual(updated.body.server.port, 18083, "новый порт");
        assertEqual(updated.body.server.max_players, 100, "новый max_players");
        assertEqual(updated.body.server.is_premium, true, "новый is_premium");
        assertEqual(updated.body.server.host, "127.0.0.1", "host сохраняется при обновлении других полей");
        const list = await admin.mainClient.get("/server/all");
        const listed = list.body.find((item) => item.id === serverId);
        assertEqual(listed.name, "renamed server", "список серверов обновляется сразу");
        const cases = [
            [{ mode: "global" }, "server.mode_invalid", "неизвестный режим"],
            [{ name: 123 }, "server.name_not_string", "имя не строка"],
            [{ name: "" }, "server.name_length", "пустое имя"],
            [{ host: "" }, "server.host_invalid", "пустой host"],
            [{ port: 0 }, "server.port_invalid", "порт 0"],
            [{ port: 70000 }, "server.port_invalid", "порт больше 65535"],
            [{ max_players: 0 }, "server.max_players_invalid", "max_players равен 0"],
            [{ is_premium: "yes" }, "server.is_premium_invalid", "is_premium не булев"],
            [{ mode: "public" }, "server.domain_required", "публичный режим без домена"],
            [{ mode: "public", domain: "bad domain!" }, "server.domain_invalid", "домен с недопустимыми символами"],
            [{ mode: "public", domain: 123 }, "server.domain_not_string", "домен не строка"]
        ];
        for (const [body, code, label] of cases) {
            const response = await put(`/admin/servers/${serverId}`, body, headers);
            assertStatus(response, 400, label);
            assertCode(response, code, label);
        }
        const unknown = await put("/admin/servers/999999999", { name: "nothing" }, headers);
        assertStatus(unknown, 400, "обновление несуществующего сервера");
        assertCode(unknown, "server.not_found", "обновление несуществующего сервера");
        const invalidId = await put("/admin/servers/abc", { name: "nothing" }, headers);
        assertStatus(invalidId, 400, "обновление сервера с id не числом");
        assertCode(invalidId, "server.id_invalid", "обновление сервера с id не числом");
        const noBody = await fetchRaw(mainBaseUrl, "PUT", `/admin/servers/${serverId}`, undefined, headers);
        assertStatus(noBody, 400, "обновление сервера без тела");
        assertCode(noBody, "common.empty_body", "обновление сервера без тела");
        const unchanged = await admin.mainClient.get("/server/all");
        assertEqual(unchanged.body.find((item) => item.id === serverId).name, "renamed server", "неудачные обновления не меняют сервер");
    } finally {
        const removed = await remove(`/admin/servers/${serverId}`, headers);
        assertStatus(removed, 200, "удаление сервера");
    }
});

test("main_admin: удаление сервера", async () => {
    const admin = await createMainAdmin();
    const headers = adminHeaders(admin.mainToken);
    const created = await admin.mainClient.post("/admin/servers", localServer(), { headers });
    const serverId = created.body.server.id;
    const removed = await remove(`/admin/servers/${serverId}`, headers);
    assertStatus(removed, 200, "удаление сервера");
    assertEqual(removed.body.ok, true, "удаление сервера вернуло ok");
    const list = await admin.mainClient.get("/server/all");
    assertOk(list.body.find((item) => item.id === serverId) === undefined, "удалённый сервер пропадает из списка");
    const again = await remove(`/admin/servers/${serverId}`, headers);
    assertStatus(again, 400, "повторное удаление сервера");
    assertCode(again, "server.not_found", "повторное удаление сервера");
    const invalidId = await remove("/admin/servers/abc", headers);
    assertStatus(invalidId, 400, "удаление сервера с id не числом");
    assertCode(invalidId, "server.id_invalid", "удаление сервера с id не числом");
});

test("main_admin: список пользователей", async () => {
    const admin = await createMainAdmin();
    const headers = adminHeaders(admin.mainToken);
    const stem = uniqueName("au");
    const users = [];
    for (const suffix of ["c", "a", "b"]) {
        const client = createMainClient();
        users.push(await createMainUser(client, await registerUser(client, { username: `${stem}_${suffix}`, password: PASSWORD })));
    }
    const created = users.map((user) => user.credentials.username);
    const expected = [...created].sort();
    const search = await admin.mainClient.get(`/admin/users?search=${stem}`, { headers });
    assertStatus(search, 200, "поиск пользователей");
    assertEqual(search.body.total, 3, "найдено по уникальной подстроке");
    assertEqual(search.body.page, 1, "страница по умолчанию");
    assertEqual(search.body.limit, 50, "лимит по умолчанию");
    assertEqual(search.body.users.map((user) => user.username).join(","), created.join(","), "сортировка по умолчанию — по id");
    const first = search.body.users[0];
    assertEqual(first.id > 0, true, "id пользователя");
    assertEqual(first.is_admin, false, "is_admin пользователя");
    assertEqual(first.is_premium, false, "is_premium пользователя");
    assertOk(first.created_at !== undefined, "created_at пользователя");
    assertEqual(first.session_active, true, "пользователь вошёл — сессия активна");
    const byName = await admin.mainClient.get(`/admin/users?search=${stem}&sort_by=username`, { headers });
    assertEqual(byName.body.users.map((user) => user.username).join(","), expected.join(","), "сортировка по имени по возрастанию");
    const byNameDesc = await admin.mainClient.get(`/admin/users?search=${stem}&sort_by=username&sort_order=desc`, { headers });
    assertEqual(byNameDesc.body.users.map((user) => user.username).join(","), [...expected].reverse().join(","), "сортировка по имени по убыванию");
    const byDate = await admin.mainClient.get(`/admin/users?search=${stem}&sort_by=created_at&sort_order=desc`, { headers });
    assertEqual(byDate.body.users.map((user) => user.username).join(","), [...created].reverse().join(","), "сортировка по дате по убыванию");
    const page = await admin.mainClient.get(`/admin/users?search=${stem}&limit=2`, { headers });
    assertEqual(page.body.users.length, 2, "лимит страниц");
    assertEqual(page.body.total, 3, "total не зависит от лимита");
    const secondPage = await admin.mainClient.get(`/admin/users?search=${stem}&limit=2&page=2`, { headers });
    assertEqual(secondPage.body.page, 2, "вторая страница");
    assertEqual(secondPage.body.users.map((user) => user.username).join(","), created.slice(2).join(","), "вторая страница продолжает список");
    const clamped = await admin.mainClient.get(`/admin/users?search=${stem}&limit=500`, { headers });
    assertEqual(clamped.body.limit, 100, "лимит ограничен 100");
    const invalidPage = await admin.mainClient.get(`/admin/users?search=${stem}&page=abc&limit=0`, { headers });
    assertEqual(invalidPage.body.page, 1, "некорректная страница заменяется первой");
    assertEqual(invalidPage.body.limit, 50, "некорректный лимит заменяется значением по умолчанию");
    const admins = await admin.mainClient.get(`/admin/users?search=${admin.credentials.username}&is_admin=true`, { headers });
    assertEqual(admins.body.total, 1, "фильтр администраторов");
    const notAdmins = await admin.mainClient.get(`/admin/users?search=${admin.credentials.username}&is_admin=false`, { headers });
    assertEqual(notAdmins.body.total, 0, "фильтр не-администраторов");
    const premiumUpdate = await put(`/admin/users/${first.id}`, { is_premium: true, premium_months: 1 }, headers);
    assertStatus(premiumUpdate, 200, "установка is_premium из админки");
    assertEqual(premiumUpdate.body.user.is_premium, true, "премиум выдан из админки");
    assertOk(Number(premiumUpdate.body.user.premium_until) > Math.floor(Date.now() / 1000), "срок премиума в будущем");
    const premium = await admin.mainClient.get(`/admin/users?search=${stem}&is_premium=true`, { headers });
    assertEqual(premium.body.total, 1, "фильтр премиум-пользователей");
    assertEqual(premium.body.users[0].username, created[0], "имя премиум-пользователя");
    assertOk(Number(premium.body.users[0].premium_until) > Math.floor(Date.now() / 1000), "срок премиума в списке");
    const all = await admin.mainClient.get("/admin/users", { headers });
    assertOk(all.body.total >= 4, "список без фильтров содержит всех пользователей");
});

test("main_admin: обновление пользователя", async () => {
    const admin = await createMainAdmin();
    const headers = adminHeaders(admin.mainToken);
    const user = await createMainUser();
    const profile = await user.mainClient.get("/user/profile", { headers: user.mainClient.bearer(user.mainToken) });
    const userId = profile.body.id;
    const update = (body) => put(`/admin/users/${userId}`, body, headers);
    const nowSeconds = Math.floor(Date.now() / 1000);
    const premium = await update({ is_premium: true, premium_months: 1 });
    assertStatus(premium, 200, "установка is_premium");
    assertEqual(premium.body.user.id, userId, "id пользователя в ответе");
    assertEqual(premium.body.user.is_premium, true, "is_premium в ответе");
    assertEqual(premium.body.user.is_admin, false, "is_admin в ответе");
    const firstUntil = Number(premium.body.user.premium_until);
    assertOk(firstUntil > nowSeconds + 27 * 86400 && firstUntil < nowSeconds + 32 * 86400, `срок премиума через месяц: ${firstUntil}`);
    const extended = await update({ is_premium: true, premium_months: 2 });
    assertStatus(extended, 200, "продление премиума");
    const extendedUntil = Number(extended.body.user.premium_until);
    assertOk(extendedUntil > firstUntil + 58 * 86400 && extendedUntil < firstUntil + 63 * 86400, `срок премиума продлевается на два месяца: ${extendedUntil}`);
    const cases = [
        [{}, "user.update_fields_required", "пустое обновление"],
        [{ is_admin: "yes" }, "user.flags_invalid_admin", "is_admin не булев"],
        [{ is_premium: 1 }, "user.flags_invalid_premium", "is_premium не булев"],
        [{ is_premium: true }, "user.premium_months_required", "премиум без срока"],
        [{ is_premium: true, premium_months: 0 }, "user.premium_months_invalid", "ноль месяцев"],
        [{ is_premium: true, premium_months: 25 }, "user.premium_months_invalid", "слишком длинный срок"],
        [{ is_premium: true, premium_months: 1.5 }, "user.premium_months_invalid", "дробные месяцы"],
        [{ is_premium: false, premium_months: 3 }, "user.premium_months_without_grant", "месяцы без выдачи премиума"],
        [{ tg_chat_id: "abc" }, "user.tg_chat_id_number", "tg_chat_id не число"],
        [{ tg_chat_id: -1 }, "user.tg_chat_id_positive", "tg_chat_id отрицательный"],
        [{ telegram: "bad name!" }, "user.telegram_invalid", "telegram с недопустимыми символами"],
        [{ telegram: 123 }, "user.telegram_not_string", "telegram не строка"]
    ];
    for (const [body, code, label] of cases) {
        const response = await update(body);
        assertStatus(response, 400, label);
        assertCode(response, code, label);
    }
    const both = await update({ is_admin: true, telegram: "handle" });
    assertStatus(both, 200, "флаги и telegram одним запросом");
    assertEqual(both.body.user.is_admin, true, "is_admin после обновления");
    assertEqual(both.body.user.telegram, "handle", "telegram после обновления");
    const chat = await update({ tg_chat_id: "777" });
    assertStatus(chat, 200, "обновление tg_chat_id");
    assertEqual(chat.body.user.tg_chat_id, 777, "tg_chat_id приводится к числу");
    const userProfile = await user.mainClient.get("/user/profile", { headers: user.mainClient.bearer(user.mainToken) });
    assertEqual(userProfile.body.is_premium, true, "is_premium в профиле игрока");
    assertEqual(userProfile.body.is_admin, true, "is_admin в профиле игрока");
    assertEqual(userProfile.body.tg_chat_id, 777, "tg_chat_id в профиле игрока");
    assertEqual(Number(userProfile.body.premium_until), extendedUntil, "срок премиума в профиле игрока");
    const flagsOnly = await update({ is_admin: false, is_premium: false });
    assertEqual(flagsOnly.body.user.telegram, "handle", "обновление флагов сохраняет telegram");
    assertEqual(flagsOnly.body.user.is_premium, false, "премиум снят");
    assertOk(flagsOnly.body.user.premium_until === null || flagsOnly.body.user.premium_until === undefined, "срок премиума очищен");
    const regranted = await update({ is_premium: true, premium_months: 1 });
    assertStatus(regranted, 200, "повторная выдача премиума");
    postgresUpdate(`UPDATE users SET premium_until = now() - interval '1 day' WHERE id = ${userId};`);
    const expiredProfile = await user.mainClient.get("/user/profile", { headers: user.mainClient.bearer(user.mainToken) });
    assertEqual(expiredProfile.body.is_premium, false, "истёкший премиум не активен в профиле");
    assertOk(Number(expiredProfile.body.premium_until) < nowSeconds, "срок истёкшего премиума в прошлом");
    const noBody = await fetchRaw(mainBaseUrl, "PUT", `/admin/users/${userId}`, undefined, headers);
    assertStatus(noBody, 400, "обновление пользователя без тела");
    assertCode(noBody, "common.empty_body", "обновление пользователя без тела");
    const broken = await fetchRaw(mainBaseUrl, "PUT", `/admin/users/${userId}`, "{\"is_admin\":", headers);
    assertStatus(broken, 400, "обновление пользователя с битым JSON");
    assertCode(broken, "common.empty_body", "обновление пользователя с битым JSON");
    const unknown = await put("/admin/users/999999999", { is_premium: true, premium_months: 1 }, headers);
    assertStatus(unknown, 400, "обновление несуществующего пользователя");
    assertCode(unknown, "user.not_found", "обновление несуществующего пользователя");
    const invalidId = await put("/admin/users/abc", { is_premium: true, premium_months: 1 }, headers);
    assertStatus(invalidId, 400, "обновление пользователя с id не числом");
    assertCode(invalidId, "user.id_invalid", "обновление пользователя с id не числом");
});

test("main_admin: сессия пользователя", async () => {
    const admin = await createMainAdmin();
    const headers = adminHeaders(admin.mainToken);
    const user = await createMainUser();
    const profile = await user.mainClient.get("/user/profile", { headers: user.mainClient.bearer(user.mainToken) });
    const userId = profile.body.id;
    const active = await admin.mainClient.get(`/admin/users/${userId}/session`, { headers });
    assertStatus(active, 200, "статус сессии");
    assertEqual(active.body.user_id, userId, "user_id в статусе сессии");
    assertEqual(active.body.active, true, "сессия активна");
    const ended = await remove(`/admin/users/${userId}/session`, headers);
    assertStatus(ended, 200, "завершение сессии");
    assertEqual(ended.body.ok, true, "завершение сессии вернуло ok");
    const inactive = await admin.mainClient.get(`/admin/users/${userId}/session`, { headers });
    assertEqual(inactive.body.active, false, "сессия неактивна после завершения");
    const closed = await user.mainClient.get("/user/profile", { headers: user.mainClient.bearer(user.mainToken) });
    assertStatus(closed, 401, "токен игрока после завершения сессии");
    const again = await remove(`/admin/users/${userId}/session`, headers);
    assertStatus(again, 200, "повторное завершение сессии");
    const unknown = await admin.mainClient.get("/admin/users/999999999/session", { headers });
    assertEqual(unknown.body.active, false, "сессия несуществующего пользователя неактивна");
    const invalidId = await admin.mainClient.get("/admin/users/abc/session", { headers });
    assertStatus(invalidId, 400, "статус сессии с id не числом");
    assertCode(invalidId, "user.id_invalid", "статус сессии с id не числом");
    const invalidEnd = await remove("/admin/users/abc/session", headers);
    assertCode(invalidEnd, "user.id_invalid", "завершение сессии с id не числом");
});

test("main_admin: удаление пользователя", async () => {
    const admin = await createMainAdmin();
    const headers = adminHeaders(admin.mainToken);
    const ownProfile = await admin.mainClient.get("/user/profile", { headers: admin.mainClient.bearer(admin.mainToken) });
    const self = await remove(`/admin/users/${ownProfile.body.id}`, headers);
    assertStatus(self, 400, "удаление самого себя");
    assertCode(self, "user.self_remove_forbidden", "удаление самого себя");
    const user = await createMainUser();
    const profile = await user.mainClient.get("/user/profile", { headers: user.mainClient.bearer(user.mainToken) });
    const userId = profile.body.id;
    const removed = await remove(`/admin/users/${userId}`, headers);
    assertStatus(removed, 200, "удаление пользователя");
    assertEqual(removed.body.ok, true, "удаление пользователя вернуло ok");
    const closed = await user.mainClient.get("/user/profile", { headers: user.mainClient.bearer(user.mainToken) });
    assertStatus(closed, 401, "токен удалённого пользователя");
    const login = await user.mainClient.post("/auth/login", { identifier: user.credentials.username, password: user.credentials.password }, { headers: captchaHeaders() });
    assertStatus(login, 401, "вход удалённого пользователя");
    const again = await remove(`/admin/users/${userId}`, headers);
    assertStatus(again, 400, "повторное удаление пользователя");
    assertCode(again, "user.not_found", "повторное удаление пользователя");
    const invalidId = await remove("/admin/users/abc", headers);
    assertStatus(invalidId, 400, "удаление пользователя с id не числом");
    assertCode(invalidId, "user.id_invalid", "удаление пользователя с id не числом");
});

test("main_admin: ключ администратора выдаётся только HttpOnly-cookie с ротацией", async () => {
    const admin = await createMainAdmin();
    const anonymous = createMainClient();
    const staleCookie = admin.mainClient.cookieHeader;

    const first = await admin.mainClient.post("/auth/admin/key", { admin_key: secrets.admin }, { headers: admin.mainClient.bearer(admin.mainToken) });
    assertStatus(first, 200, "повторная выдача ключа");
    const cookies = first.headers.getSetCookie().filter((raw) => raw.startsWith("admin_key="));
    assertEqual(cookies.length, 1, "выдана ровно одна cookie admin_key");
    const raw = cookies[0].toLowerCase();
    assertOk(raw.includes("httponly"), "cookie admin_key помечена HttpOnly");
    assertOk(raw.includes("samesite=strict"), "cookie admin_key помечена SameSite=Strict");
    assertOk(raw.includes("secure"), "cookie admin_key помечена Secure");
    assertOk(raw.includes("path=/"), "cookie admin_key ограничена Path=/");

    const rotated = await admin.mainClient.get("/admin/servers", { headers: admin.mainClient.bearer(admin.mainToken) });
    assertStatus(rotated, 200, "доступ с новым ключом");

    const stale = await anonymous.get("/admin/servers", { headers: { ...anonymous.bearer(admin.mainToken), cookie: staleCookie } });
    assertStatus(stale, 403, "старый ключ после ротации");
    assertCode(stale, "admin.key_invalid", "старый ключ после ротации");
});
