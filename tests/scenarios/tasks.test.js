// tests/scenarios/tasks.test.js
import { test, after } from "node:test";
import {
    createFullUser, finishUser, createRichUser, getAdmin, closeAdmin, adminLua, adminLuaJson, adminSql, adminQuery, setUserState, setCellState,
    getState, requestOk, takeEvent, spawnCells, findCell, userCells, clearTimers, ensureMainServer, uniqueName
} from "../lib/fixtures.js";
import { assertOk, assertEqual, assertStatus } from "../lib/assert.js";

after(async () => {
    await closeAdmin();
});

const RICH = { money: 5000, limit_money: 20000, wood: 2000, stone: 2000, iron: 2000, gold: 2000, limit_resources: 10000, energy: 40 };
const LOGGER = 1, BARRACKS = 9, INFANTRY = 0, NEUTRAL = -1, PIXEL_SIZE = 15;
const nowSeconds = () => Math.floor(Date.now() / 1000);
const runTask = (admin, name) => adminLua(admin, `require("tasks.works.${name}").run()`, {}, `задача ${name}`);
const luaHeader = "local cjson = require(\"cjson\")\nlocal sqlite = require(\"db.sqlite.sqlite\")\n";

test("tasks: интервал тика равен трём минутам", async () => {
    const admin = await getAdmin();
    const interval = await adminLuaJson(admin, 'log(require("services.tick.seconds")())', {}, "интервал тика");
    assertEqual(interval, 180, "тик мира выполняется раз в 3 минуты");
});

test("tasks: энергия за тик равна уровню Мэрии", async () => {
    const admin = await getAdmin();
    const amounts = await adminLuaJson(admin, `
local cjson = require("cjson")
local type_id = require("states.build.type_id")
local energy = require("states.build.energy")
log(cjson.encode(energy[type_id.capital]))
    `, {}, "энергия Мэрии");

    assertEqual(amounts[0], 1, "Мэрия 1 уровня даёт 1 энергию");
    assertEqual(amounts[2], 3, "Мэрия 3 уровня даёт 3 энергии");
    assertEqual(amounts[4], 5, "Мэрия 5 уровня даёт 5 энергии");
});

test("tasks: тик начисляет добычу, энергию и монеты и уведомляет подписчиков", async () => {
    const context = await createRichUser(RICH);
    try {
        const admin = await getAdmin();
        const userId = context.user.id;
        const { capital, free } = await spawnCells(admin, userId);
        await requestOk(context.connection, "grid_build_buy", { x: free[0].x, y: free[0].y, build_type: LOGGER }, "покупка лесопилки");
        await clearTimers(admin, free[0]);
        await setUserState(admin, userId, { creation_cost: 100 });
        const before = await findCell(admin, free[0].x, free[0].y);
        assertOk(Number(before.wood) >= 5006, "запас дерева клетки не восстанавливается");
        await context.connection.sendOnly("user_camera", { x: 400 - capital.x * PIXEL_SIZE, y: 300 - capital.y * PIXEL_SIZE, scale: 1, width: 800, height: 600 });
        await takeEvent(context.connection, "chunks_update");
        const moneyBefore = (await getState(context.connection)).money;
        context.connection.events.length = 0;

        await runTask(admin, "tick");

        const after = await findCell(admin, free[0].x, free[0].y);
        assertEqual(Number(after.wood), Number(before.wood) - 9, "лесопилка первого уровня добыла 9 дерева");
        const state = await getState(context.connection);
        assertEqual(state.wood, 2009, "добытое дерево начислено игроку");
        assertEqual(state.energy, 40, "энергия: 40 - постройка + 1 за тик");
        assertEqual(state.money, moneyBefore + 1, "за тик начисляется одна монета");
        const cost = await adminQuery(admin, `SELECT creation_cost FROM users WHERE id = ${userId};`, "цена клетки");
        assertOk(Math.abs(Number(cost[0].creation_cost) - 90) < 0.000001, "цена клетки снижена на 10% за тик");
        const push = await takeEvent(context.connection, "user_get_data");
        assertEqual(push.type, "user_get_data", "игрок уведомлён об обновлении данных");
        const first = await takeEvent(context.connection, "cell_update");
        const updates = [first, ...context.connection.events.filter((event) => event.type === "cell_update")];
        assertOk(updates.some((event) => Number(event.data.x) === Number(free[0].x) && Number(event.data.y) === Number(free[0].y)), "подписчик чанка получил обновление клетки лесопилки");
    } finally {
        await finishUser(context);
    }
});

test("tasks: премиум даёт +20% к добыче ресурсов", async () => {
    const context = await createRichUser(RICH);
    try {
        const admin = await getAdmin();
        const userId = context.user.id;
        const { free } = await spawnCells(admin, userId);
        await requestOk(context.connection, "grid_build_buy", { x: free[0].x, y: free[0].y, build_type: LOGGER }, "покупка лесопилки");
        await clearTimers(admin, free[0]);
        await setUserState(admin, userId, { creation_cost: 100 });
        const before = await findCell(admin, free[0].x, free[0].y);
        assertOk(Number(before.wood) >= 5006, "запас дерева клетки не восстанавливается");

        await setUserState(admin, userId, { is_premium: 1, premium_until: nowSeconds() + 86400 });
        await runTask(admin, "tick");
        const premiumCell = await findCell(admin, free[0].x, free[0].y);
        assertEqual(Number(premiumCell.wood), Number(before.wood) - 10, "премиум лесопилка добыла 10 дерева вместо 9");
        const premiumState = await getState(context.connection);
        assertEqual(premiumState.wood, 2010, "премиум игрок получил 10 дерева");

        await setUserState(admin, userId, { is_premium: 1, premium_until: nowSeconds() - 60 });
        await setCellState(admin, free[0].x, free[0].y, { wood: Number(before.wood) });
        await runTask(admin, "tick");
        const expiredCell = await findCell(admin, free[0].x, free[0].y);
        assertEqual(Number(expiredCell.wood), Number(before.wood) - 9, "истёкший премиум не даёт бонуса");
        const expiredState = await getState(context.connection);
        assertEqual(expiredState.wood, 2019, "истёкший премиум оставил обычную добычу");
    } finally {
        await finishUser(context);
    }
});

test("tasks: тик восстанавливает месторождения до предела", async () => {
    const context = await createRichUser(RICH);
    try {
        const admin = await getAdmin();
        const { free } = await spawnCells(admin, context.user.id);
        await setCellState(admin, free[0].x, free[0].y, { wood: 10, stone: 10, iron: 10, gold: 10 });
        await setCellState(admin, free[1].x, free[1].y, { wood: 4995 });
        await setCellState(admin, free[2].x, free[2].y, { build_type: LOGGER, build_level: 1, build_timer: nowSeconds() + 3600, wood: 10 });
        await setCellState(admin, free[3].x, free[3].y, { build_type: 7, build_level: 1, build_timer: null, wood: 10 });
        await runTask(admin, "tick");
        const depleted = await findCell(admin, free[0].x, free[0].y);
        assertEqual(Number(depleted.wood), 11, "дерево восстанавливается на 1");
        assertEqual(Number(depleted.stone), 11, "камень восстанавливается на 1");
        assertEqual(Number(depleted.iron), 11, "железо восстанавливается на 1");
        assertEqual(Number(depleted.gold), 11, "золото восстанавливается на 1");
        const capped = await findCell(admin, free[1].x, free[1].y);
        assertEqual(Number(capped.wood), 4996, "дерево восстанавливается до предела 5000");
        assertEqual(Number(capped.stone), 10000, "запас выше предела не растёт");
        const extractor = await findCell(admin, free[2].x, free[2].y);
        assertEqual(Number(extractor.wood), 10, "клетка с добытчиком не восстанавливается");
        const fortress = await findCell(admin, free[3].x, free[3].y);
        assertEqual(Number(fortress.wood), 11, "здание без добычи не мешает восстановлению");
    } finally {
        await finishUser(context);
    }
});

test("tasks: бонус клана увеличивает добычу и развивает квест клана", async () => {
    const context = await createRichUser(RICH);
    try {
        const admin = await getAdmin();
        const connection = context.connection;
        const clanId = await requestOk(connection, "clans_create", { name: uniqueName("cq") }, "создание клана");
        const { free } = await spawnCells(admin, context.user.id);
        await requestOk(connection, "grid_build_buy", { x: free[0].x, y: free[0].y, build_type: LOGGER }, "покупка лесопилки");
        await clearTimers(admin, free[0]);
        await adminSql(admin, `UPDATE clans SET bank = 2700000 WHERE id = ${Number(clanId)};`, "казна клана");
        await adminSql(admin, `UPDATE clan_quests SET progress = 19995 WHERE clan_id = ${Number(clanId)} AND quest_key = 'mine';`, "прогресс кланового квеста");
        const before = await findCell(admin, free[0].x, free[0].y);
        const stateBefore = await getState(connection);
        await runTask(admin, "tick");
        const after = await findCell(admin, free[0].x, free[0].y);
        assertEqual(Number(after.wood), Number(before.wood) - 10, "казна от 2700000 даёт бонус 20%: добыто 10 вместо 9");
        const quest = await adminQuery(admin, `SELECT level, progress FROM clan_quests WHERE clan_id = ${Number(clanId)} AND quest_key = 'mine';`, "клановый квест");
        assertEqual(Number(quest[0].level), 1, "клановый квест на добычу выполнен");
        assertEqual(Number(quest[0].progress), 0, "прогресс кланового квеста сброшен");
        const state = await getState(connection);
        assertEqual(state.wood, stateBefore.wood + 10 + 40, "добыча и награда кланового квеста деревом");
        assertEqual(state.stone, stateBefore.stone + 20, "награда кланового квеста камнем");
        assertEqual(state.iron, stateBefore.iron + 10, "награда кланового квеста железом");
        assertEqual(state.energy, stateBefore.energy + 1 + 1, "энергия за тик и за клановый квест");
    } finally {
        await finishUser(context);
    }
});

test("tasks: добыча нескольких зданий не переполняет склад", async () => {
    const context = await createRichUser(RICH);
    try {
        const admin = await getAdmin();
        const userId = context.user.id;
        const { free } = await spawnCells(admin, userId);
        const miners = free.slice(0, 3);
        for (const cell of miners) {
            await setCellState(admin, cell.x, cell.y, { build_type: LOGGER, build_level: 1, build_timer: null, wood: 5000 });
        }
        await setUserState(admin, userId, { wood: 99, limit_resources: 100 });

        const first = await adminLuaJson(admin, luaHeader + `
local cells, users = require("services.grid.build.factory")()
log(cjson.encode({ cells = #cells, users = #users }))
        `, {}, "добыча нескольких зданий");
        assertOk(Number(first.users) >= 1, "фабрика обработала игроков");
        assertEqual((await getState(context.connection)).wood, 100, "склад заполнен ровно до лимита");
        const total = await adminQuery(admin, `SELECT SUM(wood) AS total FROM cells WHERE user_id = ${userId} AND build_type = ${LOGGER};`, "месторождения");
        assertEqual(Number(total[0].total), 3 * 5000 - 1, "добыт ровно один ресурс вместо трёх");

        const second = await adminLuaJson(admin, luaHeader + `
local cells, users = require("services.grid.build.factory")()
log(cjson.encode({ cells = #cells, users = #users }))
        `, {}, "повторная добыча при полном складе");
        assertEqual((await getState(context.connection)).wood, 100, "склад не переполняется");
        const totalAfter = await adminQuery(admin, `SELECT SUM(wood) AS total FROM cells WHERE user_id = ${userId} AND build_type = ${LOGGER};`, "месторождения после простоя");
        assertEqual(Number(totalAfter[0].total), 3 * 5000 - 1, "месторождения не добываются в минус");
    } finally {
        await finishUser(context);
    }
});

test("tasks: налог лорда не переполняет его склад", async () => {
    const lord = await createRichUser(RICH);
    const vassal = await createRichUser(RICH);
    try {
        const admin = await getAdmin();
        const { free } = await spawnCells(admin, vassal.user.id);
        const miners = free.slice(0, 3);
        for (const cell of miners) {
            await setCellState(admin, cell.x, cell.y, {
                build_type: LOGGER, build_level: 1, build_timer: null, wood: 5000, invader_id: lord.user.id
            });
        }
        await adminSql(admin, `INSERT INTO vassal_taxes (lord_id, vassal_id, tax) VALUES (${lord.user.id}, ${vassal.user.id}, 20);`, "налог лорда");
        await setUserState(admin, lord.user.id, { wood: 19, limit_resources: 20 });
        await setUserState(admin, vassal.user.id, { wood: 0, limit_resources: 10000 });

        await adminLuaJson(admin, luaHeader + `
local cells, users = require("services.grid.build.factory")()
log(cjson.encode({ cells = #cells, users = #users }))
        `, {}, "добыча с налогом");

        assertEqual((await getState(lord.connection)).wood, 20, "склад лорда заполнен ровно до лимита");
        assertEqual((await getState(vassal.connection)).wood, 26, "вассалу начислена добыча за вычетом налога");
    } finally {
        await finishUser(lord);
        await finishUser(vassal);
    }
});

test("tasks: распад неактивного игрока превращает клетку в нейтральную", async () => {
    const context = await createFullUser({ spawn: true });
    const admin = await getAdmin();
    const userId = context.user.id;
    try {
        const cells = await userCells(admin, userId);
        assertEqual(cells.length, 5, "у игрока 5 клеток");
        const spots = cells.map((cell) => `(${Number(cell.x)}, ${Number(cell.y)})`).join(", ");
        await setUserState(admin, userId, { last_active_at: nowSeconds() - 28 * 86400 });
        const decayed = await adminLuaJson(admin, `
local cjson = require("cjson")
local cells, users = require("services.grid.decay")()
log(cjson.encode({ cells = #cells, users = #users }))
        `, {}, "распад неактивных игроков");
        assertOk(Number(decayed.cells) >= 1, `нейтрализована хотя бы одна клетка: ${decayed.cells}`);
        const owned = await adminQuery(admin, `SELECT COUNT(*) AS total FROM cells WHERE user_id = ${userId};`, "клетки игрока");
        assertEqual(Number(owned[0].total), 4, "нейтрализована одна клетка неактивного игрока");
        const neutral = await adminQuery(admin, `SELECT COUNT(*) AS total FROM cells WHERE user_id = ${NEUTRAL} AND (x, y) IN (${spots});`, "нейтральные клетки");
        assertEqual(Number(neutral[0].total), 1, "нейтрализованная клетка стала нейтральной");
        const counter = await adminQuery(admin, `SELECT count_cells FROM users WHERE id = ${userId};`, "счётчик клеток");
        assertEqual(Number(counter[0].count_cells), 4, "счётчик клеток уменьшен");
    } finally {
        await setUserState(admin, userId, { last_active_at: nowSeconds() });
        await finishUser(context);
    }
});

test("tasks: удаление одного процента нейтральных клеток", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        const { free } = await spawnCells(admin, context.user.id);
        await setCellState(admin, free[0].x, free[0].y, { user_id: NEUTRAL });
        await setCellState(admin, free[1].x, free[1].y, { user_id: NEUTRAL });
        const count = async () => Number((await adminQuery(admin, `SELECT COUNT(*) AS total FROM cells WHERE user_id = ${NEUTRAL};`, "нейтральные клетки"))[0].total);
        const before = await count();
        const removed = await adminLuaJson(admin, `
local cjson = require("cjson")
local cells, users = require("services.grid.neutral_remove")()
log(cjson.encode({ cells = #cells, users = #users }))
        `, {}, "удаление нейтральных клеток");
        const after = await count();
        assertEqual(removed.cells, Math.max(1, Math.ceil(before / 100)), "за запуск удаляется 1% нейтральных клеток, минимум одна");
        assertEqual(before - after, removed.cells, "нейтральные клетки удалены из базы");
    } finally {
        await finishUser(context);
    }
});

test("tasks: блокировки зданий и юнитов снимаются по истечении таймера", async () => {
    const context = await createRichUser(RICH);
    try {
        const admin = await getAdmin();
        const { free } = await spawnCells(admin, context.user.id);
        await requestOk(context.connection, "grid_build_buy", { x: free[0].x, y: free[0].y, build_type: LOGGER }, "покупка лесопилки");
        await requestOk(context.connection, "grid_build_buy", { x: free[1].x, y: free[1].y, build_type: BARRACKS }, "покупка казармы");
        await clearTimers(admin, free[1]);
        await setUserState(admin, context.user.id, { limit_military: 200, limit_squads: 10 });
        await requestOk(context.connection, "grid_unit_buy", { x: free[1].x, y: free[1].y, army_type: INFANTRY, army_count: 1 }, "наём пехоты");
        assertOk(Number((await findCell(admin, free[0].x, free[0].y)).build_timer) > nowSeconds(), "строительство заблокировано таймером");
        assertOk(Number((await findCell(admin, free[1].x, free[1].y)).unit_timer) > nowSeconds(), "юниты заблокированы таймером");

        await runTask(admin, "build_unlocks");
        await runTask(admin, "unit_unlocks");
        assertOk(Number((await findCell(admin, free[0].x, free[0].y)).build_timer) > nowSeconds(), "будущий таймер строительства сохраняется");
        assertOk(Number((await findCell(admin, free[1].x, free[1].y)).unit_timer) > nowSeconds(), "будущий таймер юнитов сохраняется");

        await setCellState(admin, free[0].x, free[0].y, { build_timer: nowSeconds() - 5 });
        await setCellState(admin, free[1].x, free[1].y, { unit_timer: nowSeconds() - 5 });
        await runTask(admin, "build_unlocks");
        await runTask(admin, "unit_unlocks");
        assertEqual((await findCell(admin, free[0].x, free[0].y)).build_timer, "NULL", "блокировка здания снята");
        assertEqual((await findCell(admin, free[1].x, free[1].y)).unit_timer, "NULL", "блокировка юнитов снята");
        assertEqual(Number((await findCell(admin, free[1].x, free[1].y)).army_count), 1, "армия на месте после снятия блокировки");
    } finally {
        await finishUser(context);
    }
});

test("tasks: ежедневная выдача квестов", async () => {
    const context = await createRichUser(RICH);
    try {
        const admin = await getAdmin();
        const connection = context.connection;
        const userId = context.user.id;
        const info = await requestOk(connection, "quests_info", {}, "квесты до");
        assertEqual(info.daily.length, 3, "три ежедневных квеста после спавна");
        await adminSql(admin, `UPDATE user_quest_state SET daily_day = 1 WHERE user_id = ${userId};`, "сброс дня выдачи");
        connection.events.length = 0;
        const granted = await adminLuaJson(admin, `${luaHeader}local run = require("services.quests.daily.run")\nlog(tostring(run()))`, {}, "выдача ежедневных квестов");
        assertEqual(granted >= 1, true, `ежедневные квесты выданы игрокам со сброшенным днём: ${granted}`);
        const state = await adminQuery(admin, `SELECT daily_day FROM user_quest_state WHERE user_id = ${userId};`, "день выдачи");
        assertOk(Number(state[0].daily_day) > 1, "день ежедневной выдачи обновлён");
        const after = await requestOk(connection, "quests_info", {}, "квесты после выдачи");
        assertEqual(after.daily.length, 3, "снова три ежедневных квеста");
        assertOk(after.daily.every((quest) => !info.daily.some((old) => old.id === quest.id)), "ежедневные квесты заменены новыми");
        assertOk(after.daily.every((quest) => quest.is_daily === 1 && quest.done === 0), "ежедневные квесты отмечены и не выполнены");
        await takeEvent(connection, "quests_update");
        await runTask(admin, "quests_daily");
        const again = await adminLuaJson(admin, `${luaHeader}local run = require("services.quests.daily.run")\nlog(tostring(run()))`, {}, "повторная выдача");
        assertEqual(again, 0, "в тот же день квесты повторно не выдаются");
    } finally {
        await finishUser(context);
    }
});

test("tasks: содержание кланов", async () => {
    const context = await createRichUser(RICH);
    try {
        const admin = await getAdmin();
        const connection = context.connection;
        await requestOk(connection, "clans_create", { name: uniqueName("fee") }, "создание клана");
        await requestOk(connection, "clans_deposit", { amount: 1000 }, "вклад");
        assertEqual((await requestOk(connection, "clans_info", {}, "информация о клане")).clan.bank, 1000, "казна пополнена");
        const runMaintenance = () => adminLuaJson(admin, `${luaHeader}local updated, err = require("services.clans.maintenance.run")()\nlog(cjson.encode({ updated = updated or -1, err = tostring(err) }))`, {}, "списание содержания");
        const first = await runMaintenance();
        assertEqual(first.err, "nil", "списание выполнено без ошибки");
        assertOk(first.updated >= 1, `списание затронуло хотя бы один клан: ${first.updated}`);
        assertEqual((await requestOk(connection, "clans_info", {}, "казна после списания")).clan.bank, 900, "списано 10% казны");
        await runMaintenance();
        assertEqual((await requestOk(connection, "clans_info", {}, "казна после повторного списания")).clan.bank, 810, "списание выполняется на остаток казны");
        await runTask(admin, "clan_maintenance");
    } finally {
        await finishUser(context);
    }
});

test("tasks: ежедневная статистика пишет снапшот и отправляет отчёт", async () => {
    const context = await createRichUser({ ...RICH, money: 100, wood: 10, stone: 10, iron: 10, gold: 10 });
    try {
        const admin = await getAdmin();
        const userId = context.user.id;
        context.connection.events.length = 0;
        await runTask(admin, "stats");
        const rows = await adminQuery(admin, `SELECT day, count_cells, money, wealth, military FROM user_stats WHERE user_id = ${userId};`, "снапшот");
        assertEqual(rows.length, 1, "один снапшот на день");
        assertEqual(Number(rows[0].count_cells), 5, "клетки в снапшоте");
        assertEqual(Number(rows[0].money), 100, "монеты в снапшоте");
        assertEqual(Number(rows[0].wealth), 200, "богатство: 100 + 10 + 15 + 25 + 50");
        const push = await takeEvent(context.connection, "mail_new");
        assertEqual(push.data.kind, "system", "отчёт приходит в системный диалог");
        assertEqual(push.data.from_name, "Администрация", "отправитель отчёта");
        assertEqual(push.data.message_kind, "report", "тип письма — отчёт");
        assertOk(/^Ежедневный отчёт за \d{2}\.\d{2}\.\d{4}$/.test(push.data.subject), `тема отчёта: ${push.data.subject}`);
        assertOk(push.data.body.includes("Территория: 5 клеток (+5)"), "в отчёте рост территории");
        assertOk(push.data.body.includes("Богатство: 200 монет (+200)"), "в отчёте рост богатства");
        const list = await requestOk(context.connection, "mail_list", {}, "список писем");
        const system = list.chats.find((chat) => chat.kind === "system");
        assertOk(system !== undefined, "системный диалог в списке");
        assertEqual(system.peer_name, "Администрация", "собеседник системного диалога");
        assertEqual(system.last_kind, "report", "последнее письмо — отчёт");
        await runTask(admin, "stats");
        const updated = await adminQuery(admin, `SELECT COUNT(*) AS total FROM user_stats WHERE user_id = ${userId};`, "снапшоты за день");
        assertEqual(Number(updated[0].total), 1, "снапшот за день заменяется, а не дублируется");
    } finally {
        await finishUser(context);
    }
});

test("tasks: очистка просроченных писем и старых сообщений чата", async () => {
    const context = await createRichUser(RICH);
    const peer = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        const userId = context.user.id;
        await requestOk(context.connection, "chat_send", { message: `cleanup ${uniqueName("msg")}` }, "сообщение чата");
        await requestOk(context.connection, "mail_send", { recipient: peer.user.id, body: "просроченное письмо" }, "письмо");
        const deleted = await adminLuaJson(admin, `
local cjson = require("cjson")
local sqlite = require("db.sqlite.sqlite")
sqlite:execute("UPDATE messages SET expires_at = ? WHERE sender_id = ?", os.time() - 60, params.user_id)
sqlite:execute("UPDATE chat_messages SET created_at = ? WHERE sender_id = ?", os.time() - 91 * 24 * 3600, params.user_id)
local mail = require("services.mail.cleanup")()
local chat = require("services.chat.cleanup")()
log(cjson.encode({ mail = mail, chat = chat }))
        `, { user_id: userId }, "очистка почты и чата");
        assertEqual(deleted.mail, 1, "удалено одно просроченное письмо");
        assertEqual(deleted.chat, 1, "удалено одно старое сообщение чата");
        const left = await adminQuery(admin, `SELECT (SELECT COUNT(*) FROM messages WHERE sender_id = ${userId}) AS mail, (SELECT COUNT(*) FROM chat_messages WHERE sender_id = ${userId}) AS chat;`, "остаток");
        assertEqual(Number(left[0].mail), 0, "просроченных писем не осталось");
        assertEqual(Number(left[0].chat), 0, "старых сообщений чата не осталось");
        await runTask(admin, "stats");
    } finally {
        await finishUser(context);
        await finishUser(peer);
    }
});

test("tasks: пересчёт ценности игроков и отправка рейтинга в main", async () => {
    const admin = await getAdmin();
    await ensureMainServer(admin);
    const context = await createRichUser({ money: 0, wood: 0, stone: 0, iron: 0, gold: 0, energy: 0, captured_territories: 0, value: 0 });
    try {
        const userId = context.user.id;
        const value = async () => Number((await adminQuery(admin, `SELECT value FROM users WHERE id = ${userId};`, "ценность"))[0].value);
        await runTask(admin, "liders");
        const base = await value();
        assertOk(base > 0, `ценность игрока со столицей, танком и пятью клетками больше нуля: ${base}`);
        await setUserState(admin, userId, { money: 100 });
        await runTask(admin, "liders");
        assertEqual(await value(), base + 2, "100 монет добавляют 2 ценности");
        await setUserState(admin, userId, { captured_territories: 3 });
        await runTask(admin, "liders");
        const total = await value();
        assertEqual(total, base + 32, "3 захваченные клетки добавляют 30 ценности");
        const board = await context.mainClient.get("/server/liders?server_id=1", { headers: context.mainClient.bearer(context.mainToken) });
        assertStatus(board, 200, "рейтинг в main");
        assertEqual(Number(board.body.me.value), total, "ценность игрока доставлена в main");
        assertEqual(Number(board.body.me.captured_territories), 3, "захваченные клетки доставлены в main");
        assertEqual(typeof board.body.me.rank, "number", "место игрока в рейтинге");
    } finally {
        await finishUser(context);
    }
});

test("tasks: очистка истёкших заявок и закончившихся пактов", async () => {
    const sender = await createRichUser(RICH);
    const target = await createRichUser(RICH);
    try {
        const admin = await getAdmin();
        const requestId = await requestOk(sender.connection, "pact_create", { target_id: target.user.id, days: 1 }, "заявка");
        assertEqual((await getState(sender.connection)).energy, 39, "заявка стоит энергию");
        const expired = await adminLuaJson(admin, `
local cjson = require("cjson")
local sqlite = require("db.sqlite.sqlite")
sqlite:execute("UPDATE pact_requests SET expires_at = ? WHERE id = ?", os.time() - 60, params.pact_id)
local count, ended = require("services.pacts.cleanup")()
log(cjson.encode({ expired = count, ended = ended }))
        `, { pact_id: requestId }, "очистка истёкшей заявки");
        assertEqual(expired.expired, 1, "удалена одна истёкшая заявка");
        assertEqual(expired.ended, 0, "законченных пактов нет");
        assertEqual((await getState(sender.connection)).energy, 40, "энергия возвращена за истёкшую заявку");
        assertEqual((await requestOk(sender.connection, "pact_outgoing", {}, "исходящие заявки")).length, 0, "истёкшая заявка удалена");

        const pactId = await requestOk(sender.connection, "pact_create", { target_id: target.user.id, days: 1 }, "вторая заявка");
        assertEqual(await requestOk(target.connection, "pact_accept", { pact_id: pactId }, "принятие заявки"), true, "заявка принята");
        assertEqual((await requestOk(sender.connection, "pact_active", {}, "активные пакты")).length, 1, "пакт активен");
        sender.connection.events.length = 0;
        target.connection.events.length = 0;
        const ended = await adminLuaJson(admin, `
local cjson = require("cjson")
local sqlite = require("db.sqlite.sqlite")
sqlite:execute("UPDATE pact_requests SET pact_expires_at = ? WHERE id = ?", os.time() - 60, params.pact_id)
local count, finished = require("services.pacts.cleanup")()
log(cjson.encode({ expired = count, ended = finished }))
        `, { pact_id: pactId }, "очистка закончившегося пакта");
        assertEqual(ended.expired, 0, "истёкших заявок нет");
        assertEqual(ended.ended, 1, "удалён один закончившийся пакт");
        for (const context of [sender, target]) {
            const push = await takeEvent(context.connection, "mail_new");
            assertEqual(push.data.message_kind, "pact", "уведомление об окончании пакта");
            const info = typeof push.data.data === "string" ? JSON.parse(push.data.data) : push.data.data;
            assertEqual(info.type, "ended", "тип уведомления");
            assertEqual(info.days, 1, "длительность закончившегося пакта");
            assertEqual((await requestOk(context.connection, "pact_active", {}, "активные пакты")).length, 0, "пакт больше не активен");
        }
        await runTask(admin, "pacts");
    } finally {
        await finishUser(sender);
        await finishUser(target);
    }
});

test("tasks: рассылка по фильтрам и системные сообщения", async () => {
    const poor = await createRichUser({ ...RICH, money: 500 });
    const rich = await createRichUser({ ...RICH, money: 5000 });
    try {
        const admin = await getAdmin();
        const subject = `Рассылка ${uniqueName("bc")}`;
        const body = "Текст рассылки для интеграционных тестов";
        poor.connection.events.length = 0;
        rich.connection.events.length = 0;
        const result = await adminLuaJson(admin, `
local cjson = require("cjson")
local sent, err = require("services.mail.broadcast")({ subject = params.subject, body = params.body, min_money = 4000 })
log(cjson.encode({ sent = sent or -1, err = tostring(err) }))
        `, { subject, body }, "рассылка");
        assertEqual(result.err, "nil", "рассылка выполнена без ошибки");
        assertOk(result.sent >= 1, `письмо доставлено хотя бы одному игроку с монетами от 4000: ${result.sent}`);
        const push = await takeEvent(rich.connection, "mail_new");
        assertEqual(push.data.kind, "system", "рассылка приходит в системный диалог");
        assertEqual(push.data.from_name, "Администрация", "отправитель рассылки");
        assertEqual(push.data.message_kind, "system", "тип письма");
        assertEqual(push.data.subject, subject, "тема рассылки");
        assertEqual(push.data.body, body, "текст рассылки");
        assertEqual(poor.connection.events.filter((event) => event.type === "mail_new").length, 0, "игрок с монетами меньше 4000 не получил рассылку");
        const invalid = await adminLuaJson(admin, `
local cjson = require("cjson")
local broadcast = require("services.mail.broadcast")
local system_send = require("services.mail.system_send")
local results = {}
local cases = { { subject = "", body = "b" }, { subject = "s", body = "" }, { subject = "s", body = "b", min_cells = 1.5 }, { subject = "s", body = "b", max_money = "x" }, { subject = "s", body = "b", search = string.rep("a", 65) } }
for i = 1, #cases do
    local _, err = broadcast(cases[i])
    results[#results + 1] = err or "ok"
end
local _, err_text = broadcast("text")
results[#results + 1] = err_text or "ok"
local _, err_kind = system_send(params.user_id, "other", "s", "b", nil)
results[#results + 1] = err_kind or "ok"
log(cjson.encode(results))
        `, { user_id: poor.user.id }, "валидация рассылки");
        assertEqual(invalid.join(","), "mail.broadcast_subject_invalid,mail.broadcast_body_invalid,mail.broadcast_filter_invalid,mail.broadcast_filter_invalid,mail.broadcast_filter_invalid,mail.broadcast_filter_invalid,mail.send_failed", "коды ошибок рассылки и системных сообщений");
    } finally {
        await finishUser(poor);
        await finishUser(rich);
    }
});