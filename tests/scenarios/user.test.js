// tests/scenarios/user.test.js
import { test, after } from "node:test";
import { createFullUser, finishUser, createMainClient, createGameClient, createMainUser, createGuest, registerUser, loginUser, captchaHeaders, fetchRaw, getAdmin, closeAdmin, setUserState } from "../lib/fixtures.js";
import { assertStatus, assertCode, assertEqual, assertOk, assertWsError, assertHasField } from "../lib/assert.js";
import { toPlain } from "../lib/luaser.js";
import { mainBaseUrl } from "../infra/env.js";

after(async () => {
    await closeAdmin();
});

test("user: профиль по Bearer токену", async () => {
    const context = await createFullUser();
    try {
        const response = await context.mainClient.get("/user/profile", { headers: context.mainClient.bearer(context.mainToken) });
        assertStatus(response, 200, "профиль main");
        assertEqual(response.body.id, context.user.id, "id пользователя");
        assertEqual(response.body.username, context.credentials.username, "username в профиле");
    } finally {
        await finishUser(context);
    }
});

test("user: профиль без авторизации", async () => {
    const client = createMainClient();
    const response = await client.get("/user/profile");
    assertStatus(response, 401, "профиль без токена");
    assertCode(response, "common.not_authorized", "профиль без токена");
});

test("user: профиль с несуществующим токеном", async () => {
    const client = createMainClient();
    const fakeToken = "a".repeat(43);
    const response = await client.get("/user/profile", { headers: client.bearer(fakeToken) });
    assertStatus(response, 401, "профиль с фейковым токеном");
    assertCode(response, "common.not_authorized", "профиль с фейковым токеном");
});

test("user: профиль на game по Bearer токену", async () => {
    const context = await createFullUser();
    try {
        const response = await context.gameClient.get("/auth/profile", { headers: context.gameClient.bearer(context.token) });
        assertStatus(response, 200, "профиль game");
        assertEqual(response.body.id, context.user.id, "id пользователя в game");
    } finally {
        await finishUser(context);
    }
});

test("user: профиль на game без авторизации", async () => {
    const client = createGameClient();
    const response = await client.get("/auth/profile");
    assertStatus(response, 401, "профиль game без токена");
    assertCode(response, "common.not_authorized", "профиль game без токена");
});

test("user: данные пользователя по WS", async () => {
    const context = await createFullUser();
    try {
        const response = await context.connection.request("user_get_data");
        assertOk(!response.error, `user_get_data: ${response.error || "ok"}`);
        assertHasField(response.data, "id", "user_get_data");
        assertEqual(response.data.id, context.user.id, "id в данных пользователя");
    } finally {
        await finishUser(context);
    }
});

test("user: справочник состояний по WS", async () => {
    const context = await createFullUser();
    try {
        const response = await context.connection.request("default_states");
        assertOk(!response.error, `default_states: ${response.error || "ok"}`);
        const states = toPlain(response.data);
        assertHasField(states, "build", "default_states");
        assertHasField(states, "resource", "default_states");
        assertHasField(states, "unit", "default_states");
        assertHasField(states, "ai", "default_states");
    } finally {
        await finishUser(context);
    }
});

test("user: прогресс обучения сохраняется", async () => {
    const context = await createFullUser();
    try {
        const response = await context.connection.request("user_tutorial", { stage: 1, step: 2 });
        assertOk(!response.error, `user_tutorial: ${response.error || "ok"}`);
        assertEqual(response.data, true, "user_tutorial результат");
    } finally {
        await finishUser(context);
    }
});

test("user: некорректная стадия обучения", async () => {
    const context = await createFullUser();
    try {
        const response = await context.connection.request("user_tutorial", { stage: 99, step: 1 });
        assertWsError(response, "tutorial.stage_invalid", "некорректная стадия");
    } finally {
        await finishUser(context);
    }
});

test("user: некорректный шаг обучения", async () => {
    const context = await createFullUser();
    try {
        const response = await context.connection.request("user_tutorial", { stage: 1, step: 500 });
        assertWsError(response, "tutorial.step_invalid", "некорректный шаг");
    } finally {
        await finishUser(context);
    }
});

test("user: некорректные данные камеры", async () => {
    const context = await createFullUser();
    try {
        const response = await context.connection.request("user_camera", { x: "left", y: 0, scale: 1, width: 800, height: 600 });
        assertWsError(response, "user.camera_invalid", "некорректная камера");
    } finally {
        await finishUser(context);
    }
});

test("user: сообщение без типа", async () => {
    const context = await createFullUser();
    try {
        const response = await context.connection.request(undefined, {});
        assertWsError(response, "ws.type_not_found", "сообщение без типа");
    } finally {
        await finishUser(context);
    }
});

test("user: неизвестный тип сообщения", async () => {
    const context = await createFullUser();
    try {
        const response = await context.connection.request("totally_unknown_type", {});
        assertWsError(response, "ws.handler_not_found", "неизвестный тип");
    } finally {
        await finishUser(context);
    }
});

test("user: битые бинарные данные не роняют соединение", async () => {
    const context = await createFullUser();
    try {
        context.connection.ws.send(new Uint8Array([0x01, 0x02, 0x03]), { binary: true });
        const probe = await context.connection.request("default_states");
        assertOk(!probe.error, "соединение живо после битых данных");
        assertEqual(context.connection.closed, false, "соединение не закрыто сервером");
    } finally {
        await finishUser(context);
    }
});

test("user: WS вход с неверным токеном закрывается с 4001", async () => {
    const { GameConnection } = await import("../lib/ws.js");
    const fakeToken = "b".repeat(43);
    let failure = null;
    try {
        await new GameConnection().open(fakeToken);
    } catch (err) {
        failure = err;
    }
    assertOk(failure !== null, "соединение должно быть отклонено");
    assertOk(/код 4001/.test(failure.message), `ожидалось закрытие 4001, факт: ${failure.message}`);
});

test("user: поля профиля main", async () => {
    const context = await createMainUser();
    const response = await context.mainClient.get("/user/profile", { headers: context.mainClient.bearer(context.mainToken) });
    assertStatus(response, 200, "профиль main");
    assertEqual(response.body.id > 0, true, "id игрока положительный");
    assertEqual(response.body.username, context.credentials.username, "username в профиле");
    assertEqual(response.body.is_admin, false, "is_admin у обычного игрока");
    assertEqual(response.body.is_premium, false, "is_premium у обычного игрока");
    assertOk(response.body.created_at !== undefined, "created_at в профиле");
    assertOk(response.body.email === null || response.body.email === undefined, "email до привязки отсутствует");
    assertOk(response.body.is_guest === null || response.body.is_guest === undefined, "is_guest отсутствует у обычного игрока");
    assertEqual(response.headers.get("cache-control"), "no-store", "профиль не кэшируется");
});

test("user: telegram без авторизации", async () => {
    const client = createMainClient();
    const response = await client.post("/user/telegram", { telegram: "handle" });
    assertStatus(response, 401, "telegram без токена");
    assertCode(response, "common.not_authorized", "telegram без токена");
});

test("user: валидация telegram", async () => {
    const { mainClient, mainToken } = await createMainUser();
    const cases = [
        [undefined, "common.empty_body", "telegram без тела"],
        [{}, "user.telegram_required", "telegram без полей"],
        [{ telegram: 123 }, "user.telegram_not_string", "telegram не строка"],
        [{ telegram: "bad name!" }, "user.telegram_invalid", "telegram с недопустимыми символами"],
        [{ telegram: "a".repeat(65) }, "user.telegram_too_long", "слишком длинный telegram"],
        [{ tg_chat_id: "abc" }, "user.tg_chat_id_number", "tg_chat_id не число"],
        [{ tg_chat_id: 0 }, "user.tg_chat_id_positive", "tg_chat_id равен нулю"],
        [{ tg_chat_id: -5 }, "user.tg_chat_id_positive", "tg_chat_id отрицательный"]
    ];
    for (const [body, code, label] of cases) {
        const response = await mainClient.post("/user/telegram", body, { headers: mainClient.bearer(mainToken) });
        assertStatus(response, 400, label);
        assertCode(response, code, label);
    }
    const broken = await fetchRaw(mainBaseUrl, "POST", "/user/telegram", "{\"telegram\":", mainClient.bearer(mainToken));
    assertStatus(broken, 400, "telegram с битым JSON");
    assertCode(broken, "common.empty_body", "telegram с битым JSON");
});

test("user: telegram обновляется", async () => {
    const { mainClient, mainToken } = await createMainUser();
    const headers = mainClient.bearer(mainToken);
    const response = await mainClient.post("/user/telegram", { telegram: "  @handle  ", tg_chat_id: "12345" }, { headers });
    assertStatus(response, 200, "обновление telegram");
    assertHasField(response.body, "user", "обновление telegram вернуло игрока");
    assertEqual(response.body.user.telegram, "handle", "символ @ и пробелы обрезаются");
    assertEqual(response.body.user.tg_chat_id, 12345, "tg_chat_id приводится к числу");
    assertEqual(response.body.user.is_admin, false, "is_admin в ответе");
    const profile = await mainClient.get("/user/profile", { headers });
    assertEqual(profile.body.telegram, "handle", "telegram в профиле");
    assertEqual(profile.body.tg_chat_id, 12345, "tg_chat_id в профиле");
    const chatOnly = await mainClient.post("/user/telegram", { tg_chat_id: 54321 }, { headers });
    assertStatus(chatOnly, 200, "обновление только tg_chat_id");
    assertEqual(chatOnly.body.user.telegram, "handle", "telegram сохраняется при обновлении tg_chat_id");
    assertEqual(chatOnly.body.user.tg_chat_id, 54321, "tg_chat_id обновлён");
    const blank = await mainClient.post("/user/telegram", { telegram: "   " }, { headers });
    assertStatus(blank, 200, "пустой telegram");
    assertEqual(blank.body.user.telegram, "handle", "пустой telegram не стирает прежнее значение");
});

test("user: telegram гостевого аккаунта", async () => {
    const client = createMainClient();
    const token = await createGuest(client);
    const response = await client.post("/user/telegram", { telegram: "handle" }, { headers: client.bearer(token) });
    assertStatus(response, 400, "telegram гостя");
    assertCode(response, "user.not_found", "telegram гостя");
});

test("user: выход без авторизации", async () => {
    const client = createMainClient();
    const response = await client.post("/user/logout", {});
    assertStatus(response, 401, "выход без токена");
    assertCode(response, "common.not_authorized", "выход без токена");
});

test("user: выход из сессии", async () => {
    const client = createMainClient();
    const credentials = await registerUser(client);
    const token = await loginUser(client, credentials);
    const logout = await client.post("/user/logout", {}, { headers: client.bearer(token) });
    assertStatus(logout, 200, "выход");
    assertEqual(logout.body.ok, true, "выход вернул ok");
    assertEqual(client.cookie, null, "cookie сессии очищена после выхода");
    const profile = await client.get("/user/profile", { headers: client.bearer(token) });
    assertStatus(profile, 401, "профиль после logout");
    assertCode(profile, "common.not_authorized", "профиль после logout");
    const again = await client.post("/user/logout", {}, { headers: client.bearer(token) });
    assertStatus(again, 401, "повторный выход тем же токеном");
    assertCode(again, "common.not_authorized", "повторный выход тем же токеном");
    const relogin = await client.post("/auth/login", { identifier: credentials.username, password: credentials.password }, { headers: captchaHeaders() });
    assertStatus(relogin, 200, "вход после выхода");
});

test("user: смена цвета только с премиумом и за энергию", async () => {
    const context = await createFullUser({ spawn: true });
    const admin = await getAdmin();
    try {
        await setUserState(admin, context.user.id, { energy: 5 });
        const initial = await context.connection.request("user_get_data");
        const initialColor = initial.data.color;
        const denied = await context.connection.request("user_color_set", {});
        assertWsError(denied, "user.color_premium_required", "цвет без премиума");
        const before = await context.connection.request("user_get_data");
        assertEqual(before.data.color, initialColor, "цвет не изменился без премиума");
        assertEqual(before.data.energy, 5, "энергия не списана без премиума");
        await setUserState(admin, context.user.id, { is_premium: true, premium_until: null, energy: 1 });
        await context.connection.sendOnly("user_camera", {
            x: 400 - context.spawnResponse.data.x * 15,
            y: 300 - context.spawnResponse.data.y * 15,
            scale: 1,
            width: 800,
            height: 600
        });
        const chunksUpdate = await context.connection.waitEvent("chunks_update", 5000);
        assertOk(chunksUpdate !== undefined, "получено событие chunks_update");
        let ownCell = null;
        for (let i = 0; i < chunksUpdate.data.length; i++) {
            const chunk = chunksUpdate.data[i];
            for (let j = 0; j < chunk.length; j++) {
                if (chunk[j].user_id === context.user.id) ownCell = chunk[j];
            }
        }
        assertOk(ownCell !== null, "клетка игрока в чанке");
        assertEqual(ownCell.user_premium, 1, "признак премиума владельца в клетке");
        const changed = await context.connection.request("user_color_set", {});
        assertOk(!changed.error, `смена цвета: ${changed.error || "ok"}`);
        assertEqual(/^#[0-9a-f]{6}$/.test(changed.data.color), true, "цвет в формате #RRGGBB");
        assertOk(changed.data.color !== initialColor, "цвет изменён случайно");
        const after = await context.connection.request("user_get_data");
        assertEqual(after.data.color, changed.data.color, "цвет сохранён");
        assertEqual(after.data.energy, 0, "смена цвета стоила 1 энергию");
        const empty = await context.connection.request("user_color_set", {});
        assertWsError(empty, "common.not_enough_energy", "цвет без энергии");
        const stale = await context.connection.request("user_get_data");
        assertEqual(stale.data.color, changed.data.color, "цвет не изменился без энергии");
    } finally {
        await finishUser(context);
    }
});