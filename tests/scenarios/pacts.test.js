// tests/scenarios/pacts.test.js
import { test } from "node:test";
import { createFullUser, finishUser } from "../lib/fixtures.js";
import { assertOk, assertWsError, assertEqual } from "../lib/assert.js";

test("pacts: некорректный получатель пакта", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("pact_create", { target_id: 0, days: 3 });
        assertWsError(response, "pacts.target_invalid", "некорректный получатель");
    } finally {
        await finishUser(context);
    }
});

test("pacts: некорректная длительность пакта", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const peer = await createFullUser({ spawn: true });
        const response = await context.connection.request("pact_create", { target_id: peer.user.id, days: "week" });
        assertOk(response.error !== undefined, "некорректная длительность отклонена");
        await finishUser(peer);
    } finally {
        await finishUser(context);
    }
});

test("pacts: поиск с пустым именем", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("pact_search", { name: "   " });
        assertWsError(response, "pacts.name_invalid", "пустое имя для поиска");
    } finally {
        await finishUser(context);
    }
});

test("pacts: активные пакты", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("pact_active", {});
        assertOk(!response.error, `pact_active: ${response.error || "ok"}`);
        assertEqual(Array.isArray(response.data), true, "активные пакты являются массивом");
    } finally {
        await finishUser(context);
    }
});

test("pacts: входящие заявки", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("pact_incoming", {});
        assertOk(!response.error, `pact_incoming: ${response.error || "ok"}`);
    } finally {
        await finishUser(context);
    }
});

test("pacts: исходящие заявки", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("pact_outgoing", {});
        assertOk(!response.error, `pact_outgoing: ${response.error || "ok"}`);
    } finally {
        await finishUser(context);
    }
});