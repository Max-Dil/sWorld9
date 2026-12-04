// tests/scenarios/market.test.js
import { test } from "node:test";
import { createFullUser, finishUser } from "../lib/fixtures.js";
import { assertOk, assertWsError, assertEqual } from "../lib/assert.js";

test("market: некорректный тип ресурса", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("market_list", { resource: 123 });
        assertWsError(response, "market.resource_invalid", "некорректный ресурс");
    } finally {
        await finishUser(context);
    }
});

test("market: некорректная максимальная цена", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("market_list", { resource: "wood", max_price: 0 });
        assertWsError(response, "market.price_invalid", "некорректная цена");
    } finally {
        await finishUser(context);
    }
});

test("market: список предложений", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("market_list", { resource: "wood" });
        assertOk(!response.error, `market_list: ${response.error || "ok"}`);
        assertEqual(Array.isArray(response.data), true, "список предложений является массивом");
    } finally {
        await finishUser(context);
    }
});

test("market: создание лота с некорректным количеством", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("market_create", { resource: "wood", amount: "ten", price: 10 });
        assertOk(response.error !== undefined, "создание лота с некорректным количеством отклонено");
    } finally {
        await finishUser(context);
    }
});

test("market: мои лоты", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("market_my", {});
        assertOk(!response.error, `market_my: ${response.error || "ok"}`);
    } finally {
        await finishUser(context);
    }
});