// tests/scenarios/mail.test.js
import { test } from "node:test";
import { createFullUser, finishUser } from "../lib/fixtures.js";
import { assertOk, assertWsError, assertEqual } from "../lib/assert.js";

test("mail: пустой список входящих", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("mail_list", { page: 1, limit: 20 });
        assertOk(!response.error, `mail_list: ${response.error || "ok"}`);
        assertOk(Array.isArray(response.data) || (response.data && typeof response.data === "object"), "список писем является списком");
    } finally {
        await finishUser(context);
    }
});

test("mail: некорректная страница списка", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("mail_list", { page: 0 });
        assertWsError(response, "mail.page_invalid", "некорректная страница");
    } finally {
        await finishUser(context);
    }
});

test("mail: некорректный лимит списка", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("mail_list", { limit: 500 });
        assertWsError(response, "mail.limit_invalid", "некорректный лимит");
    } finally {
        await finishUser(context);
    }
});

test("mail: отправка без получателя", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("mail_send", { body: "текст письма" });
        assertWsError(response, "mail.recipient_invalid", "нет получателя");
    } finally {
        await finishUser(context);
    }
});

test("mail: отправка без тела письма", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("mail_send", { recipient: "someone" });
        assertWsError(response, "mail.body_invalid", "нет тела письма");
    } finally {
        await finishUser(context);
    }
});

test("mail: цена письма несуществующему получателю", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("mail_price", { recipient: "nobody_here_12345" });
        assertWsError(response, "mail.recipient_not_found", "несуществующий получатель");
    } finally {
        await finishUser(context);
    }
});

test("mail: цена письма себе", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("mail_price", { recipient: context.user.id });
        assertWsError(response, "mail.self_send", "письмо себе");
    } finally {
        await finishUser(context);
    }
});

test("mail: цена письма другому игроку", async () => {
    const sender = await createFullUser({ spawn: true });
    const peer = await createFullUser({ spawn: true });
    try {
        const response = await sender.connection.request("mail_price", { recipient: peer.user.id });
        assertOk(!response.error, `mail_price: ${response.error || "ok"}`);
        assertEqual(typeof response.data, "number", "цена письма является числом");
        assertOk(response.data > 0, `цена письма положительная, факт: ${response.data}`);
    } finally {
        await finishUser(sender);
        await finishUser(peer);
    }
});