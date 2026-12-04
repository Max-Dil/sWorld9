// tests/scenarios/user.test.js
import { test } from "node:test";
import { createFullUser, finishUser, createMainClient, createGameClient } from "../lib/fixtures.js";
import { assertStatus, assertCode, assertEqual, assertOk, assertWsError, assertHasField } from "../lib/assert.js";
import { toPlain } from "../lib/luaser.js";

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