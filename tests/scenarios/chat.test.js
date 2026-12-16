// tests/scenarios/chat.test.js
import { test, after } from "node:test";
import { createFullUser, finishUser, requestOk, expectWsError, takeEvent, getAdmin, closeAdmin } from "../lib/fixtures.js";
import { assertOk, assertWsError, assertHasField, assertEqual } from "../lib/assert.js";

after(async () => {
    await closeAdmin();
});

test("chat: отправка сообщения", async () => {
    const context = await createFullUser();
    try {
        const response = await context.connection.request("chat_send", { message: "Привет из интеграционных тестов" });
        assertOk(!response.error, `chat_send: ${response.error || "ok"}`);
        assertHasField(response, "request_id", "chat_send ответ");
    } finally {
        await finishUser(context);
    }
});

test("chat: пустое сообщение отклоняется", async () => {
    const context = await createFullUser();
    try {
        const response = await context.connection.request("chat_send", { message: "" });
        assertWsError(response, "chat.message_invalid", "пустое сообщение");
    } finally {
        await finishUser(context);
    }
});

test("chat: некорректный тип сообщения", async () => {
    const context = await createFullUser();
    try {
        const response = await context.connection.request("chat_send", { message: 12345 });
        assertWsError(response, "chat.message_invalid", "некорректный тип сообщения");
    } finally {
        await finishUser(context);
    }
});

test("chat: кулдаун повторной отправки", async () => {
    const context = await createFullUser();
    try {
        const first = await context.connection.request("chat_send", { message: "первое сообщение" });
        assertOk(!first.error, `первое сообщение: ${first.error || "ok"}`);
        const second = await context.connection.request("chat_send", { message: "второе сообщение" });
        assertWsError(second, "chat.cooldown", "кулдаун");
    } finally {
        await finishUser(context);
    }
});

test("chat: история сообщений", async () => {
    const context = await createFullUser();
    try {
        const response = await context.connection.request("chat_history", { limit: 50 });
        assertOk(!response.error, `chat_history: ${response.error || "ok"}`);
        assertOk(Array.isArray(response.data) || (response.data && typeof response.data === "object"), "история является списком");
    } finally {
        await finishUser(context);
    }
});

test("chat: некорректный лимит истории", async () => {
    const context = await createFullUser();
    try {
        const response = await context.connection.request("chat_history", { limit: 1000 });
        assertWsError(response, "chat.limit_invalid", "некорректный лимит истории");
    } finally {
        await finishUser(context);
    }
});

test("chat: слишком длинное сообщение отклоняется", async () => {
    const context = await createFullUser();
    try {
        const response = await context.connection.request("chat_send", { message: "x".repeat(201) });
        assertWsError(response, "chat.message_invalid", "сообщение длиннее 200 символов");
    } finally {
        await finishUser(context);
    }
});

test("chat: сообщение рассылается всем и попадает в историю", async () => {
    const sender = await createFullUser();
    const listener = await createFullUser();
    try {
        const text = `привет ${sender.credentials.username}`;
        const messageId = await requestOk(sender.connection, "chat_send", { message: text }, "отправка сообщения");
        assertEqual(typeof messageId, "number", "в ответе id сообщения");

        const push = await takeEvent(listener.connection, "chat_message");
        assertEqual(push.data.id, messageId, "id сообщения в рассылке");
        assertEqual(push.data.sender_id, sender.user.id, "отправитель в рассылке");
        assertEqual(push.data.sender_name, sender.credentials.username, "имя отправителя в рассылке");
        assertEqual(push.data.message, text, "текст сообщения в рассылке");
        assertEqual(typeof push.data.created_at, "number", "время сообщения в рассылке");
        assertOk(typeof push.data.sender_color === "string" && push.data.sender_color.startsWith("#"), `цвет отправителя: ${push.data.sender_color}`);
        const statePush = await takeEvent(sender.connection, "user_get_data");
        assertEqual(statePush.type, "user_get_data", "отправка сообщения пушит обновление данных игрока");

        const history = await requestOk(listener.connection, "chat_history", { limit: 5 }, "история сообщений");
        const row = history.find((message) => message.id === messageId);
        assertOk(row !== undefined, "сообщение найдено в истории");
        assertEqual(row.sender_id, sender.user.id, "отправитель в истории");
        assertEqual(row.sender_name, sender.credentials.username, "имя отправителя в истории");
        assertEqual(row.message, text, "текст сообщения в истории");
        assertEqual(row.type, "user", "тип сообщения в истории");
        assertEqual(typeof row.created_at, "number", "время сообщения в истории");
    } finally {
        await finishUser(sender);
        await finishUser(listener);
    }
});
test("chat: команды чата доступны только администраторам", async () => {
    const context = await createFullUser();
    try {
        await expectWsError(context.connection, "chat_send", { message: "/mute 12345 1h" }, "chat.command_denied", "команда без прав администратора");
        await expectWsError(context.connection, "chat_send", { message: "/ban x 1h" }, "chat.command_denied", "бан без прав администратора");
    } finally {
        await finishUser(context);
    }
});

test("chat: мут запрещает писать и снимается", async () => {
    const admin = await getAdmin();
    const target = await createFullUser();
    try {
        const result = await requestOk(admin.connection, "chat_send", { message: `/mute ${target.credentials.username} 1h` }, "мут игрока");
        assertEqual(result.command, "mute", "команда в ответе");
        assertEqual(result.username, target.credentials.username, "цель в ответе");
        assertOk(result.until > Math.floor(Date.now() / 1000), "мут на время");
        const denied = await target.connection.request("chat_send", { message: "привет" });
        assertWsError(denied, "chat.muted", "мут запрещает писать");
        await requestOk(admin.connection, "chat_send", { message: `/unmute ${target.credentials.username}` }, "снятие мута");
        const allowed = await target.connection.request("chat_send", { message: "снова пишу" });
        assertOk(!allowed.error, `после мута можно писать: ${allowed.error || "ok"}`);
    } finally {
        await finishUser(target);
    }
});

test("chat: бан удаляет сообщения игрока", async () => {
    const admin = await getAdmin();
    const target = await createFullUser();
    const listener = await createFullUser();
    try {
        const messageId = await requestOk(target.connection, "chat_send", { message: "будет удалено" }, "сообщение до бана");
        const purgePromise = takeEvent(listener.connection, "chat_purge");
        const result = await requestOk(admin.connection, "chat_send", { message: `/ban ${target.credentials.username}` }, "бан по умолчанию");
        assertEqual(result.command, "ban", "команда бан");
        assertOk(result.until > Math.floor(Date.now() / 1000) + 3600, "бан по умолчанию длиннее часа");
        const purge = await purgePromise;
        assertEqual(purge.data.sender_id, target.user.id, "purge рассылается слушателю");
        const history = await requestOk(listener.connection, "chat_history", { limit: 100 }, "история после бана");
        assertOk(history.find((row) => row.id === messageId) === undefined, "сообщения удалены из истории");
        const denied = await target.connection.request("chat_send", { message: "не могу" });
        assertWsError(denied, "chat.banned", "бан запрещает писать");
        await requestOk(admin.connection, "chat_send", { message: `/unban ${target.credentials.username}` }, "снятие бана");
        const allowed = await target.connection.request("chat_send", { message: "вернулся" });
        assertOk(!allowed.error, `после бана можно писать: ${allowed.error || "ok"}`);
    } finally {
        await finishUser(target);
        await finishUser(listener);
    }
});

test("chat: некорректные команды чата", async () => {
    const admin = await getAdmin();
    const target = await createFullUser();
    try {
        await expectWsError(admin.connection, "chat_send", { message: "/ban" }, "chat.command_usage", "без адресата");
        await expectWsError(admin.connection, "chat_send", { message: "/teleport 1 1" }, "chat.command_usage", "неизвестная команда");
        await expectWsError(admin.connection, "chat_send", { message: "/ban ghost_player_missing 2h" }, "chat.command_user_not_found", "игрок не найден");
        await expectWsError(admin.connection, "chat_send", { message: `/ban ${target.credentials.username} 2x` }, "chat.command_usage", "плохая длительность");
        await expectWsError(admin.connection, "chat_send", { message: `/ban ${admin.credentials.username} 2h` }, "chat.command_self", "сам себе");
        await expectWsError(target.connection, "chat_send", { message: `/mute ${target.credentials.username} 1h` }, "chat.command_denied", "не администратор");
    } finally {
        await finishUser(target);
    }
});