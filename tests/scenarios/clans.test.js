// tests/scenarios/clans.test.js
import { test } from "node:test";
import { createFullUser, finishUser } from "../lib/fixtures.js";
import { assertOk, assertWsError, assertEqual } from "../lib/assert.js";

test("clans: некорректное имя при создании", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("clans_create", { name: 12345 });
        assertWsError(response, "clans.name_invalid", "некорректное имя клана");
    } finally {
        await finishUser(context);
    }
});

test("clans: создание клана без ресурсов отклоняется", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("clans_create", { name: "TestClan" });
        assertWsError(response, "common.not_enough_resources", "создание клана требует 1000 золота");
    } finally {
        await finishUser(context);
    }
});

test("clans: список кланов", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("clans_list", {});
        assertOk(!response.error, `clans_list: ${response.error || "ok"}`);
        assertEqual(Array.isArray(response.data), true, "список кланов является массивом");
    } finally {
        await finishUser(context);
    }
});

test("clans: поиск кланов с некорректным запросом", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("clans_list", { query: 123 });
        assertWsError(response, "clans.query_invalid", "некорректный запрос поиска");
    } finally {
        await finishUser(context);
    }
});

test("clans: информация о клане у игрока без клана", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("clans_info", {});
        assertOk(response.error !== undefined || response.data !== undefined, "clans_info вернул ответ");
    } finally {
        await finishUser(context);
    }
});