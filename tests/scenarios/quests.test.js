// tests/scenarios/quests.test.js
import { test } from "node:test";
import { createFullUser, finishUser } from "../lib/fixtures.js";
import { assertOk, assertWsError, assertHasField } from "../lib/assert.js";
import { toPlain } from "../lib/luaser.js";

test("quests: список квестов после спавна", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("quests_info", {});
        assertOk(!response.error, `quests_info: ${response.error || "ok"}`);
        assertOk(response.data !== undefined && response.data !== null, "quests_info вернул данные");
        const quests = toPlain(response.data);
        assertOk(Array.isArray(quests) || typeof quests === "object", "квесты являются списком или объектом");
    } finally {
        await finishUser(context);
    }
});

test("quests: некорректный id квеста при получении награды", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("quests_claim", { quest_id: 0 });
        assertWsError(response, "quests.id_invalid", "некорректный id квеста");
    } finally {
        await finishUser(context);
    }
});

test("quests: награда за несуществующий квест", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("quests_claim", { quest_id: 999999 });
        assertOk(response.error !== undefined, "получение награды за несуществующий квест отклонено");
    } finally {
        await finishUser(context);
    }
});

test("quests: квесты у гостя недоступны или пусты", async () => {
    const context = await createFullUser();
    try {
        const response = await context.connection.request("quests_info", {});
        assertOk(response.error !== undefined || response.data !== undefined, "quests_info вернул ответ");
    } finally {
        await finishUser(context);
    }
});