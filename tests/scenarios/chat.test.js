// tests/scenarios/chat.test.js
import { test } from "node:test";
import { createFullUser, finishUser } from "../lib/fixtures.js";
import { assertOk, assertWsError, assertHasField } from "../lib/assert.js";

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