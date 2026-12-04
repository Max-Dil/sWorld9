// tests/scenarios/chat.test.js
import { test } from "node:test";
import { createFullUser, finishUser, requestOk, expectWsError, takeEvent } from "../lib/fixtures.js";
import { assertOk, assertWsError, assertHasField, assertEqual } from "../lib/assert.js";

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