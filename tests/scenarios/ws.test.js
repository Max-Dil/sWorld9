// tests/scenarios/ws.test.js
import { test } from "node:test";
import WebSocket from "ws";
import {
    createMainClient, createGuest, createGameClient, connectGameWs, createMainUser, exchangeCodeForToken
} from "../lib/fixtures.js";
import { assertOk, assertEqual, assertCode, assertStatus, assertWsError } from "../lib/assert.js";
import { postgresExec, postgresUpdate } from "../lib/db.js";
import { gameWsUrl, ports } from "../infra/env.js";

test("ws: вход с токеном неверной длины", async () => {
    const { GameConnection } = await import("../lib/ws.js");
    let failure = null;
    try {
        await new GameConnection().open("short_token");
    } catch (err) {
        failure = err;
    }
    assertOk(failure !== null, "соединение должно быть отклонено");
    assertOk(/код 4001/.test(failure.message), `ожидалось закрытие 4001, факт: ${failure.message}`);
});

test("ws: текстовый кадр после аутентификации закрывает соединение", async () => {
    const mainClient = createMainClient();
    const token = await createGuest(mainClient);
    const connection = await connectGameWs(token);
    const closePromise = new Promise((resolve) => {
        connection.ws.on("close", (code, reason) => resolve({ code, reason: reason.toString() }));
    });
    await new Promise((resolve) => setTimeout(resolve, 300));
    connection.ws.send("hello", { binary: false });
    const closeInfo = await closePromise;
    assertEqual(closeInfo.code, 1000, "код закрытия при текстовом кадре");
    assertEqual(closeInfo.reason, "unsupported_opcode", "причина закрытия");
});

test("ws: повторный вход под тем же токеном заменяет сессию", async () => {
    const mainClient = createMainClient();
    const token = await createGuest(mainClient);
    const first = await connectGameWs(token);
    const closePromise = new Promise((resolve) => {
        first.ws.on("close", (code, reason) => resolve({ code, reason: reason.toString() }));
    });
    const second = await connectGameWs(token);
    assertOk(second.tickInfo !== undefined, "второе соединение аутентифицировано");
    const closeInfo = await closePromise;
    assertEqual(closeInfo.code, 1000, "код закрытия старой сессии");
    assertEqual(closeInfo.reason, "session_replaced", "причина закрытия старой сессии");
    await second.close();
});

test("ws: лимит подключений с одного IP", async () => {
    const mainClient = createMainClient();
    const connections = [];
    let limitError = null;
    try {
        for (let i = 0; i < 16; i++) {
            const token = await createGuest(mainClient);
            connections.push(await connectGameWs(token, { "x-real-ip": "127.0.0.1" }));
        }
        const token = await createGuest(mainClient);
        await new Promise((resolve, reject) => {
            const ws = new WebSocket(gameWsUrl, { headers: { "x-real-ip": "127.0.0.1" } });
            ws.on("error", (err) => reject(err));
            ws.on("open", () => {
                ws.close();
                resolve();
            });
        });
    } catch (err) {
        limitError = err;
    } finally {
        for (const connection of connections) await connection.close();
    }
    assertOk(limitError !== null, "17-е соединение должно быть отклонено");
    assertOk(/429/.test(limitError.message), `ожидался HTTP 429, факт: ${limitError.message}`);
    const probe = await connectGameWs(await createGuest(mainClient));
    assertOk(probe.tickInfo !== undefined, "после освобождения лимита вход работает");
    await probe.close();
});

test("ws: подключение без токена закрывается с 4001", async () => {
    let closeInfo = null;
    await new Promise((resolve) => {
        const ws = new WebSocket(gameWsUrl);
        ws.on("open", () => {
            setTimeout(() => ws.close(1000, "test"), 2500);
        });
        ws.on("close", (code, reason) => {
            closeInfo = { code, reason: reason.toString() };
            resolve();
        });
        ws.on("error", () => {});
        setTimeout(resolve, 5000);
    });
    assertOk(closeInfo !== null, "соединение должно закрыться сервером");
    assertEqual(closeInfo.code, 4001, "код закрытия без токена");
});

test("ws: гостевой tick_info содержит точку обзора", async () => {
    const mainClient = createMainClient();
    const token = await createGuest(mainClient);
    const connection = await connectGameWs(token);
    try {
        assertEqual(connection.tickInfo.type, "tick_info", "тип tick_info");
        assertEqual(connection.tickInfo.guest, true, "гостевой флаг");
        assertEqual(typeof connection.tickInfo.server_id, "number", "server_id в tick_info");
        assertEqual(typeof connection.tickInfo.move_duration, "number", "move_duration в tick_info");
        assertOk(connection.tickInfo.last_move > 0, "last_move в tick_info содержит время последнего тика");
    } finally {
        await connection.close();
    }
});

test("ws: гостю запрещены сообщения игрока", async () => {
    const mainClient = createMainClient();
    const token = await createGuest(mainClient);
    const connection = await connectGameWs(token);
    try {
        for (const type of ["user_get_data", "user_spawn", "user_tutorial", "chat_send", "chat_history", "quests_info", "mail_list", "clans_list", "market_list", "pacts_outgoing", "vassals_list"]) {
            const response = await connection.request(type, {});
            assertWsError(response, "ws.guest_forbidden", `${type} от гостя`);
        }
        await connection.sendOnly("user_camera", { x: 0, y: 0, scale: 1, width: 800, height: 600 });
        assertEqual(connection.closed, false, "соединение гостя живо после user_camera");
        const states = await connection.request("default_states");
        assertOk(!states.error, "справочник состояний доступен гостю");
    } finally {
        await connection.close();
    }
});

test("ws: премиум сервер пускает только премиум игроков", async () => {
    const { GameConnection } = await import("../lib/ws.js");
    postgresExec(`INSERT INTO servers (id, mode, name, host, port) OVERRIDING SYSTEM VALUE VALUES (1, 'local', 'sworld test', '127.0.0.1', ${ports.gameHttp}) ON CONFLICT (id) DO NOTHING;`);
    const mainClient = createMainClient();
    const user = await createMainUser(mainClient);
    const bearer = mainClient.bearer(user.mainToken);
    try {
        postgresUpdate("UPDATE servers SET is_premium = TRUE WHERE id = 1;");
        const denied = await exchangeCodeForToken(createGameClient(), mainClient, user.mainToken);
        let failure = null;
        try {
            await new GameConnection().open(denied.token);
        } catch (err) {
            failure = err;
        }
        assertOk(failure !== null, "игрок без премиума не должен войти на премиум сервер");
        assertOk(/код 4003/.test(failure.message), `ожидалось закрытие 4003, факт: ${failure.message}`);
        assertOk(/premium_required/.test(failure.message), `ожидалась причина premium_required, факт: ${failure.message}`);

        const profile = await mainClient.get("/user/profile", { headers: bearer });
        assertStatus(profile, 200, "профиль игрока перед выдачей премиума");
        assertEqual(profile.body.is_premium, false, "премиум до выдачи отсутствует");
        postgresUpdate(`UPDATE users SET is_premium = TRUE, premium_until = now() + interval '1 month' WHERE id = ${Number(profile.body.id)};`);

        const allowed = await exchangeCodeForToken(createGameClient(), mainClient, user.mainToken);
        const connection = await connectGameWs(allowed.token);
        try {
            assertOk(connection.tickInfo !== undefined, "премиум игрок входит на премиум сервер");
            assertEqual(connection.tickInfo.type, "tick_info", "тип tick_info на премиум сервере");
        } finally {
            await connection.close();
        }
    } finally {
        postgresUpdate("UPDATE servers SET is_premium = FALSE WHERE id = 1;");
    }
});