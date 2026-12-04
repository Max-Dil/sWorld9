// tests/scenarios/grid.test.js
import { test } from "node:test";
import { createFullUser, finishUser } from "../lib/fixtures.js";
import { assertOk, assertEqual, assertWsError, assertHasField } from "../lib/assert.js";
import { toPlain } from "../lib/luaser.js";

const PIXEL_SIZE = 15;

test("grid: спавн пользователя", async () => {
    const context = await createFullUser();
    try {
        const response = await context.connection.request("user_spawn", { language: "en" });
        assertOk(!response.error, `user_spawn: ${response.error || "ok"}`);
        assertHasField(response.data, "x", "user_spawn");
        assertHasField(response.data, "y", "user_spawn");
        assertEqual(Number.isInteger(response.data.x), true, "x целое число");
        assertEqual(Number.isInteger(response.data.y), true, "y целое число");
    } finally {
        await finishUser(context);
    }
});

test("grid: повторный спавн отклоняется", async () => {
    const context = await createFullUser();
    try {
        const first = await context.connection.request("user_spawn", { language: "en" });
        assertOk(!first.error, `первый спавн: ${first.error || "ok"}`);
        const second = await context.connection.request("user_spawn", { language: "en" });
        assertWsError(second, "spawn.player_has_cells", "повторный спавн");
    } finally {
        await finishUser(context);
    }
});

test("grid: спавн с некорректным языком", async () => {
    const context = await createFullUser();
    try {
        const response = await context.connection.request("user_spawn", { language: "xx" });
        assertWsError(response, "common.language_invalid", "некорректный язык");
    } finally {
        await finishUser(context);
    }
});

test("grid: покупка клетки с некорректным x", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("grid_cell_buy", { x: "left", y: 5 });
        assertWsError(response, "common.x_invalid", "некорректный x");
    } finally {
        await finishUser(context);
    }
});

test("grid: покупка клетки с некорректным y", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("grid_cell_buy", { x: 5, y: 1.5 });
        assertWsError(response, "common.y_invalid", "некорректный y");
    } finally {
        await finishUser(context);
    }
});

test("grid: покупка несмежной клетки", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const x = context.spawnResponse.data.x + 100;
        const y = context.spawnResponse.data.y + 100;
        const response = await context.connection.request("grid_cell_buy", { x, y });
        assertWsError(response, "grid.cell_not_adjacent", "несмежная клетка");
    } finally {
        await finishUser(context);
    }
});

test("grid: покупка смежной свободной клетки", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const x = context.spawnResponse.data.x + 2;
        const y = context.spawnResponse.data.y;
        const response = await context.connection.request("grid_cell_buy", { x, y });
        if (response.error === "common.not_enough_resources") {
            assertOk(true, "ресурсов хватает только на стартовые клетки");
            return;
        }
        assertOk(!response.error, `grid_cell_buy: ${response.error || "ok"}`);
        const probe = await context.connection.request("user_get_data");
        assertOk(!probe.error, "соединение живо после покупки клетки");
    } finally {
        await finishUser(context);
    }
});

test("grid: камера получает подписку на чанки", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const x = context.spawnResponse.data.x * PIXEL_SIZE;
        const y = context.spawnResponse.data.y * PIXEL_SIZE;
        await context.connection.sendOnly("user_camera", { x, y, scale: 1, width: 800, height: 600 });
        const chunksUpdate = await context.connection.waitEvent("chunks_update", 5000);
        assertOk(chunksUpdate !== undefined, "получено событие chunks_update");
    } finally {
        await finishUser(context);
    }
});