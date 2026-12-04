// tests/scenarios/quests.test.js
import { test, after } from "node:test";
import {
    createFullUser, finishUser, createRichUser, getAdmin, adminSql, getState, spawnCells,
    requestOk, expectWsError, takeEvent, closeAdmin
} from "../lib/fixtures.js";
import { assertOk, assertWsError, assertHasField, assertEqual } from "../lib/assert.js";
import { toPlain } from "../lib/luaser.js";

after(async () => {
    await closeAdmin();
});

const RICH = { money: 5000, limit_money: 20000, wood: 0, stone: 0, iron: 0, gold: 0, limit_resources: 5000, energy: 20 };
const LOGGER = 1;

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

test("quests: идентификатор квеста должен быть целым положительным числом", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        await expectWsError(context.connection, "quests_claim", { quest_id: "abc" }, "quests.id_invalid", "id квеста не число");
        await expectWsError(context.connection, "quests_claim", { quest_id: 1.5 }, "quests.id_invalid", "дробный id квеста");
        await expectWsError(context.connection, "quests_claim", { quest_id: -1 }, "quests.id_invalid", "отрицательный id квеста");
        await expectWsError(context.connection, "quests_claim", { quest_id: 999999 }, "quests.not_found", "несуществующий квест");
    } finally {
        await finishUser(context);
    }
});

test("quests: строительство лесопилки завершает квест и выдаёт награду", async () => {
    const context = await createRichUser(RICH);
    try {
        const admin = await getAdmin();
        const { free } = await spawnCells(admin, context.user.id);
        const connection = context.connection;
        const info = await requestOk(connection, "quests_info", {}, "квесты после спавна");
        const build = info.quests.find((quest) => quest.quest_key === "build_logger");
        assertOk(build !== undefined, "квест на лесопилку активен после спавна");
        assertEqual(build.level, 1, "уровень квеста");
        assertEqual(build.progress, 0, "прогресс квеста");
        assertEqual(build.target, 1, "цель квеста");
        assertEqual(build.done, 0, "квест не выполнен");
        assertEqual(build.is_daily, 0, "квест не ежедневный");
        assertEqual(build.rewards.energy, 1, "награда энергией");
        assertEqual(build.rewards.wood, 10, "награда деревом");
        assertEqual(build.rewards.stone, 0, "награды камнем нет");
        await expectWsError(connection, "quests_claim", { quest_id: build.id }, "quests.not_done", "квест ещё не выполнен");

        await requestOk(connection, "grid_build_buy", { x: free[0].x, y: free[0].y, build_type: LOGGER }, "строительство лесопилки");
        const completed = await takeEvent(connection, "quest_completed");
        assertEqual(completed.data.quest_key, "build_logger", "уведомление о завершении квеста");
        assertEqual(completed.data.level, 1, "уровень завершённого квеста");
        assertEqual(completed.data.is_daily, 0, "завершённый квест не ежедневный");
        await takeEvent(connection, "quests_update");
        const progress = await requestOk(connection, "quests_info", {}, "квесты после строительства");
        assertEqual(progress.quests.find((quest) => quest.quest_key === "build_logger").done, 1, "квест отмечен выполненным");

        const before = await getState(connection);
        assertEqual(await requestOk(connection, "quests_claim", { quest_id: build.id }, "получение награды"), "build_logger", "в ответе ключ квеста");
        const after = await getState(connection);
        assertEqual(after.energy, before.energy + 1, "начислена энергия");
        assertEqual(after.wood, before.wood + 10, "начислено дерево");
        await takeEvent(connection, "user_get_data");
        await expectWsError(connection, "quests_claim", { quest_id: build.id }, "quests.not_found", "повторное получение награды");

        const next = await requestOk(connection, "quests_info", {}, "квесты после награды");
        assertOk(!next.quests.some((quest) => quest.quest_key === "build_logger"), "одноразовый квест не выдаётся снова");
        assertEqual(next.quests.length, info.quests.length, "число активных квестов сохраняется");
        assertEqual(next.daily.length, 3, "выдано три ежедневных квеста");
        assertEqual(typeof next.next_daily_at, "number", "время следующей ежедневной выдачи");
        for (const daily of next.daily) {
            assertEqual(daily.is_daily, 1, "ежедневный квест помечен");
            assertEqual(daily.rewards.energy, 2, "награда энергией у ежедневного квеста");
        }
    } finally {
        await finishUser(context);
    }
});

test("quests: награда не превышает лимиты энергии и склада", async () => {
    const context = await createRichUser({ ...RICH, energy: 72, wood: 4990 });
    try {
        const admin = await getAdmin();
        const { free } = await spawnCells(admin, context.user.id);
        const connection = context.connection;
        const build = (await requestOk(connection, "quests_info", {}, "квесты")).quests.find((quest) => quest.quest_key === "build_logger");
        await requestOk(connection, "grid_build_buy", { x: free[0].x, y: free[0].y, build_type: LOGGER }, "строительство лесопилки");
        assertEqual(await requestOk(connection, "quests_claim", { quest_id: build.id }, "получение награды"), "build_logger", "в ответе ключ квеста");
        const state = await getState(connection);
        assertEqual(state.energy, 72, "энергия не превышает предел 72");
        assertEqual(state.wood, 5000, "дерево не превышает лимит склада");
    } finally {
        await finishUser(context);
    }
});

test("quests: пиксельная графика засчитывается только при активном квесте", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        const connection = context.connection;
        const userId = context.user.id;
        await requestOk(connection, "quests_pixel", {}, "пиксель без активного квеста");
        const idle = await requestOk(connection, "quests_info", {}, "квесты без пиксельной графики");
        assertOk(!idle.quests.some((quest) => quest.quest_key === "pixel_graphics"), "квест пиксельной графики не активен");
        await adminSql(admin, `INSERT INTO user_quests (user_id, quest_key, level, progress, target, done, notified, is_daily, created_at) VALUES (${userId}, 'pixel_graphics', 1, 0, 1, 0, 0, 0, ${Math.floor(Date.now() / 1000)});`, "выдача квеста пиксельной графики");
        await requestOk(connection, "quests_pixel", {}, "пиксель по активному квесту");
        const completed = await takeEvent(connection, "quest_completed");
        assertEqual(completed.data.quest_key, "pixel_graphics", "уведомление о завершении квеста");
        const pixel = (await requestOk(connection, "quests_info", {}, "квесты после пикселя")).quests.find((quest) => quest.quest_key === "pixel_graphics");
        assertEqual(pixel.done, 1, "квест пиксельной графики выполнен");
        assertEqual(pixel.progress, 1, "прогресс квеста");
        assertEqual(await requestOk(connection, "quests_claim", { quest_id: pixel.id }, "награда за пиксель"), "pixel_graphics", "в ответе ключ квеста");
    } finally {
        await finishUser(context);
    }
});