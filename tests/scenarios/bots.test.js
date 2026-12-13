// tests/scenarios/bots.test.js
import { test, after } from "node:test";
import {
    createAdminUser, finishUser, requestOk, expectWsError, uniqueName, getAdmin, closeAdmin, adminLuaJson
} from "../lib/fixtures.js";
import { assertOk, assertEqual } from "../lib/assert.js";

after(async () => {
    await closeAdmin();
});

test("bots: период запуска задаётся при создании и обновлении", async () => {
    const admin = await createAdminUser();
    let botId = null;

    try {
        const connection = admin.connection;
        const meta = await requestOk(connection, "admin_bots_meta", {}, "метаданные ботов");
        assertEqual(meta.max_run_every, 1000, "максимальный период запуска");

        const created = await requestOk(connection, "admin_bots_create", {
            name: uniqueName("period"),
            model_slug: "test-model",
            model_provider: null,
            thinking: "",
            run_every: 3,
            notes: ""
        }, "создание бота");
        botId = created.id;
        assertOk(Number.isInteger(botId), "id созданного бота");

        const listed = await requestOk(connection, "admin_bots_list", {
            query: String(created.user_id)
        }, "список ботов");
        assertEqual(listed.total, 1, "найден один бот");
        assertEqual(Number(listed.bots[0].run_every), 3, "период запуска сохранён");

        await expectWsError(connection, "admin_bots_update", { id: botId, run_every: 0 },
            "bots.run_every_invalid", "период 0");
        await expectWsError(connection, "admin_bots_update", { id: botId, run_every: 1001 },
            "bots.run_every_invalid", "период больше лимита");
        await expectWsError(connection, "admin_bots_update", { id: botId, run_every: 1.5 },
            "bots.run_every_invalid", "дробный период");
        await expectWsError(connection, "admin_bots_update", { id: botId, run_every: "3" },
            "bots.run_every_invalid", "период строкой");

        await requestOk(connection, "admin_bots_update", { id: botId, run_every: 2 }, "обновление периода");
        const updated = await requestOk(connection, "admin_bots_list", {
            query: String(created.user_id)
        }, "список после обновления");
        assertEqual(Number(updated.bots[0].run_every), 2, "новый период запуска сохранён");
    } finally {
        if (botId !== null) {
            const connection = admin.connection;
            if (!connection.closed) {
                await requestOk(connection, "admin_bots_delete", { id: botId }, "удаление бота");
            }
        }
        await finishUser(admin);
    }
});

test("bots: расписание учитывает период и интервал тика", async () => {
    const admin = await getAdmin();
    const result = await adminLuaJson(admin, `
local cjson = require("cjson")
local due = require("services.bots.runner.due")
log(cjson.encode({
    first = due(nil, 3, 180, 1000),
    early = due(1000, 3, 180, 1449),
    ready = due(1000, 3, 180, 1450),
    every_tick = due(1000, 1, 180, 1001)
}))
    `, {}, "расписание ботов");

    assertEqual(result.first, true, "бот без прошлого запуска стартует сразу");
    assertEqual(result.early, false, "до истечения периода тик пропускается");
    assertEqual(result.ready, true, "по истечении периода бот запускается");
    assertEqual(result.every_tick, true, "период 1 запускает бота каждый тик");
});