// tests/scenarios/grid_build.test.js
import { test, after } from "node:test";
import {
    createFullUser, finishUser, createRichUser, getAdmin, setCellState, setUserState, getState,
    userCells, spawnCells, findCell, clearTimers, requestOk, expectWsError, takeEvent, closeAdmin
} from "../lib/fixtures.js";
import { assertOk, assertEqual } from "../lib/assert.js";

after(async () => {
    await closeAdmin();
});

const RICH = {
    money: 5000, limit_money: 20000, wood: 2000, stone: 2000, iron: 2000, gold: 2000, limit_resources: 10000, energy: 40
};
const CAPITAL = 0, LOGGER = 1, QUARRY = 2, BANK = 5, WAREHOUSE = 6, HOUSING = 8;
const nowSeconds = () => Math.floor(Date.now() / 1000);

test("grid_build: валидация параметров при покупке здания", async () => {
    const context = await createRichUser(RICH);
    const other = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        const { capital, free } = await spawnCells(admin, context.user.id);
        assertEqual(free.length, 4, "после спавна 4 свободные клетки");
        assertEqual(capital.build_level, 1, "столица первого уровня");
        assertEqual(capital.army_type, 1, "в столице стоит танк");
        assertEqual(capital.army_count, 1, "в столице один танк");
        const otherCapital = (await spawnCells(admin, other.user.id)).capital;
        const [cell] = free;
        const connection = context.connection;
        const buy = (x, y, build_type, code, label) => expectWsError(connection, "grid_build_buy", { x, y, build_type }, code, label);
        await buy(1.5, cell.y, LOGGER, "common.x_invalid", "дробный x");
        await buy(cell.x, "a", LOGGER, "common.y_invalid", "y не число");
        await buy(cell.x, cell.y, "1", "build.type_invalid", "тип здания не число");
        await buy(cell.x, cell.y, 0, "build.capital_forbidden", "нельзя построить столицу");
        await buy(capital.x + 1000, capital.y + 1000, LOGGER, "grid.cell_data_not_found", "несуществующая клетка");
        await buy(otherCapital.x, otherCapital.y, LOGGER, "grid.cell_not_own", "чужая клетка");
        await buy(cell.x, cell.y, 99, "build.type_unknown", "неизвестный тип здания");
        const state = await getState(connection);
        assertEqual(state.money, 5000, "монеты не списаны при отказах");
        assertEqual(state.energy, 40, "энергия не списана при отказах");
        assertEqual(state.count_cells, 5, "клеток после спавна 5");
    } finally {
        await finishUser(context);
        await finishUser(other);
    }
});

test("grid_build: покупка здания списывает цену, ставит таймер и расширяет лимиты", async () => {
    const context = await createRichUser(RICH);
    try {
        const admin = await getAdmin();
        const { free } = await spawnCells(admin, context.user.id);
        const [first, second, third, fourth] = free;
        const connection = context.connection;
        const userId = context.user.id;

        await setUserState(admin, userId, { energy: 0 });
        await expectWsError(connection, "grid_build_buy", { x: first.x, y: first.y, build_type: LOGGER }, "common.not_enough_energy", "нет энергии");
        await setUserState(admin, userId, { energy: 40, wood: 0 });
        await expectWsError(connection, "grid_build_buy", { x: first.x, y: first.y, build_type: QUARRY }, "common.not_enough_resources", "нет дерева для каменотни");
        await setUserState(admin, userId, { wood: 2000 });

        await requestOk(connection, "grid_build_buy", { x: first.x, y: first.y, build_type: LOGGER }, "покупка лесопилки");
        let cell = await findCell(admin, first.x, first.y);
        assertEqual(cell.build_type, LOGGER, "тип здания");
        assertEqual(cell.build_level, 1, "уровень здания");
        assertOk(Number(cell.build_timer) > nowSeconds(), "таймер строительства в будущем");
        const buildRemaining = Number(cell.build_timer) - nowSeconds();
        assertOk(buildRemaining >= 170 && buildRemaining <= 180, "здание добычи строится 3 минуты");
        let state = await getState(connection);
        assertEqual(state.money, 4990, "списана цена лесопилки");
        assertEqual(state.energy, 39, "строительство стоит 1 энергию");
        assertEqual(state.count_build_logger, 1, "счётчик лесопилок");

        await expectWsError(connection, "grid_build_buy", { x: first.x, y: first.y, build_type: LOGGER }, "build.cell_occupied", "клетка уже занята зданием");

        await requestOk(connection, "grid_build_buy", { x: second.x, y: second.y, build_type: LOGGER }, "вторая лесопилка");
        state = await getState(connection);
        assertEqual(state.money, 4979, "вторая лесопилка дороже на процент роста");
        assertEqual(state.count_build_logger, 2, "счётчик лесопилок");

        await requestOk(connection, "grid_build_buy", { x: third.x, y: third.y, build_type: BANK }, "покупка банка");
        state = await getState(connection);
        assertEqual(state.limit_money, 20500, "банк первого уровня расширяет лимит монет на 500");
        assertEqual(state.money, 4944, "списана цена банка");

        await requestOk(connection, "grid_build_buy", { x: fourth.x, y: fourth.y, build_type: WAREHOUSE }, "покупка склада");
        state = await getState(connection);
        assertEqual(state.limit_resources, 10200, "склад первого уровня расширяет лимит ресурсов на 200");
        assertEqual(state.money, 4909, "списана цена склада");
        assertEqual(state.energy, 36, "четыре постройки стоят 4 энергии");

        const cells = await userCells(admin, userId);
        assertEqual(cells.length, 5, "клеток осталось 5");
        assertEqual(cells.filter((item) => item.build_timer !== "NULL").length, 4, "на четырёх клетках идёт строительство");
    } finally {
        await finishUser(context);
    }
});

test("grid_build: повышение уровня здания", async () => {
    const context = await createRichUser(RICH);
    const other = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        const { capital, free } = await spawnCells(admin, context.user.id);
        const [first, second, third] = free;
        const connection = context.connection;
        const userId = context.user.id;
        await requestOk(connection, "grid_build_buy", { x: first.x, y: first.y, build_type: LOGGER }, "первая лесопилка");
        await requestOk(connection, "grid_build_buy", { x: second.x, y: second.y, build_type: LOGGER }, "вторая лесопилка");
        await clearTimers(admin, first);
        const otherCapital = (await spawnCells(admin, other.user.id)).capital;

        const upgrade = (x, y, code, label) => expectWsError(connection, "grid_build_upgrade", { x, y }, code, label);
        await upgrade(1.5, first.y, "common.x_invalid", "дробный x");
        await upgrade(first.x, "a", "common.y_invalid", "y не число");
        await upgrade(capital.x + 1000, capital.y + 1000, "grid.cell_data_not_found", "несуществующая клетка");
        await upgrade(otherCapital.x, otherCapital.y, "grid.cell_not_own", "чужая клетка");
        await upgrade(third.x, third.y, "build.not_found", "нет здания");
        await upgrade(second.x, second.y, "build.cell_locked", "здание ещё строится");

        await setUserState(admin, userId, { energy: 0 });
        await upgrade(first.x, first.y, "common.not_enough_energy", "нет энергии");
        await setUserState(admin, userId, { energy: 40, wood: 0 });
        await upgrade(first.x, first.y, "common.not_enough_resources", "нет дерева");
        await setUserState(admin, userId, { wood: 2000 });

        const before = await getState(connection);
        await requestOk(connection, "grid_build_upgrade", { x: first.x, y: first.y }, "повышение уровня");
        const cell = await findCell(admin, first.x, first.y);
        assertEqual(cell.build_type, LOGGER, "тип здания сохранился");
        assertEqual(cell.build_level, 2, "уровень здания повышен");
        assertOk(Number(cell.build_timer) > nowSeconds(), "после повышения снова идёт строительство");
        const after = await getState(connection);
        assertEqual(after.money, before.money - 22, "списана цена второго уровня с наценкой за две лесопилки");
        assertEqual(after.wood, before.wood - 22, "списано дерево");
        assertEqual(after.energy, before.energy - 1, "повышение стоит 1 энергию");

        await expectWsError(connection, "grid_build_upgrade", { x: first.x, y: first.y }, "build.cell_locked", "здание строится после повышения");
        await setCellState(admin, first.x, first.y, { build_level: 4, build_timer: null });
        await upgrade(first.x, first.y, "build.max_level", "максимальный уровень");
    } finally {
        await finishUser(context);
        await finishUser(other);
    }
});

test("grid_build: массовое повышение уровня зданий", async () => {
    const context = await createRichUser(RICH);
    try {
        const admin = await getAdmin();
        const { capital, free } = await spawnCells(admin, context.user.id);
        const [first, second, third] = free;
        const connection = context.connection;
        const userId = context.user.id;
        for (const cell of [first, second, third]) {
            await requestOk(connection, "grid_build_buy", { x: cell.x, y: cell.y, build_type: LOGGER }, "лесопилка");
        }

        await expectWsError(connection, "grid_build_upgrade_all", { build_type: "1" }, "build.type_invalid", "тип здания не число");
        await expectWsError(connection, "grid_build_upgrade_all", { build_type: 99 }, "build.type_unknown", "неизвестный тип здания");
        const locked = await requestOk(connection, "grid_build_upgrade_all", { build_type: LOGGER }, "все здания строятся");
        assertEqual(locked.upgraded, 0, "строящиеся здания не улучшаются");
        assertOk(locked.reason === undefined || locked.reason === null, "нет причины остановки");

        for (const cell of [first, second, third]) {
            await clearTimers(admin, cell);
        }
        await setUserState(admin, userId, { energy: 0 });
        const tired = await requestOk(connection, "grid_build_upgrade_all", { build_type: LOGGER }, "нет энергии");
        assertEqual(tired.upgraded, 0, "без энергии ничего не улучшено");
        assertEqual(tired.reason, "common.not_enough_energy", "причина остановки — энергия");

        await setUserState(admin, userId, { energy: 40, wood: 0 });
        const poor = await requestOk(connection, "grid_build_upgrade_all", { build_type: LOGGER }, "нет дерева");
        assertEqual(poor.upgraded, 0, "без ресурсов ничего не улучшено");
        assertEqual(poor.reason, "common.not_enough_resources", "причина остановки — ресурсы");

        await setUserState(admin, userId, { wood: 2000, energy: 1 });
        const single = await requestOk(connection, "grid_build_upgrade_all", { build_type: LOGGER }, "энергия на одно здание");
        assertEqual(single.upgraded, 1, "улучшено столько зданий, на сколько хватило энергии");
        assertEqual(single.reason, "common.not_enough_energy", "остановка на втором здании");
        assertEqual((await getState(connection)).energy, 0, "остаток энергии");

        for (const cell of [first, second, third]) {
            await clearTimers(admin, cell);
        }
        await setUserState(admin, userId, { energy: 40 });
        const all = await requestOk(connection, "grid_build_upgrade_all", { build_type: LOGGER }, "массовое повышение");
        assertEqual(all.upgraded, 3, "улучшены все три лесопилки");
        assertOk(all.reason === undefined || all.reason === null, "все здания улучшены без остановки");
        const levels = [];
        for (const cell of [first, second, third]) {
            const row = await findCell(admin, cell.x, cell.y);
            levels.push(row.build_level);
            assertOk(Number(row.build_timer) > nowSeconds(), `лесопилка ${cell.x}:${cell.y} снова строится`);
        }
        assertEqual(levels.filter((level) => level === 2).length, 2, "две лесопилки стали второго уровня");
        assertEqual(levels.filter((level) => level === 3).length, 1, "ранее улучшенная лесопилка стала третьего уровня");

        await clearTimers(admin, capital);
        const capitalUp = await requestOk(connection, "grid_build_upgrade_all", { build_type: CAPITAL }, "массовое повышение столицы");
        assertEqual(capitalUp.upgraded, 1, "столица улучшена");
        assertEqual((await findCell(admin, capital.x, capital.y)).build_level, 2, "столица второго уровня");
    } finally {
        await finishUser(context);
    }
});

test("grid_build: снос здания возвращает 10% цены и снимает лимиты", async () => {
    const context = await createRichUser(RICH);
    const other = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        const { capital, free } = await spawnCells(admin, context.user.id);
        const [first, second] = free;
        const connection = context.connection;
        const userId = context.user.id;
        await requestOk(connection, "grid_build_buy", { x: first.x, y: first.y, build_type: HOUSING }, "покупка жилья");
        assertEqual((await getState(connection)).limit_military, 15, "жильё первого уровня даёт 15 военных мест");
        const otherCapital = (await spawnCells(admin, other.user.id)).capital;

        const destroy = (x, y, code, label) => expectWsError(connection, "grid_build_destroy", { x, y }, code, label);
        await destroy(1.5, first.y, "common.x_invalid", "дробный x");
        await destroy(first.x, "a", "common.y_invalid", "y не число");
        await destroy(capital.x, capital.y, "build.capital_protected", "столицу нельзя снести");
        await destroy(second.x, second.y, "build.not_found", "нет здания");
        await destroy(otherCapital.x, otherCapital.y, "grid.cell_not_own", "чужая клетка");
        await destroy(capital.x + 1000, capital.y + 1000, "grid.cell_data_not_found", "несуществующая клетка");
        await destroy(first.x, first.y, "build.cell_locked", "здание ещё строится");

        await clearTimers(admin, first);
        await setUserState(admin, userId, { energy: 0 });
        await destroy(first.x, first.y, "common.not_enough_energy", "нет энергии");
        await setUserState(admin, userId, { energy: 40 });
        const before = await getState(connection);
        await requestOk(connection, "grid_build_destroy", { x: first.x, y: first.y }, "снос здания");
        const cell = await findCell(admin, first.x, first.y);
        assertEqual(cell.build_type, "NULL", "здание снесено");
        assertEqual(cell.build_level, "NULL", "уровень сброшен");
        assertEqual(cell.build_timer, "NULL", "таймер сброшен");
        assertEqual(cell.user_id, userId, "клетка осталась у владельца");
        const after = await getState(connection);
        assertEqual(after.money, before.money + 2, "возвращено 10% цены здания");
        assertEqual(after.energy, before.energy - 1, "снос стоит 1 энергию");
        assertEqual(after.count_build_housing, 0, "счётчик жилья уменьшен");
        assertEqual(after.limit_military, 0, "лимит военных снят");
    } finally {
        await finishUser(context);
        await finishUser(other);
    }
});

test("grid: удаление клетки", async () => {
    const context = await createRichUser(RICH);
    const other = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        const { capital, free } = await spawnCells(admin, context.user.id);
        const [first, second] = free;
        const connection = context.connection;
        const otherCapital = (await spawnCells(admin, other.user.id)).capital;
        const destroy = (x, y, code, label) => expectWsError(connection, "grid_destroy", { x, y }, code, label);
        await destroy(1.5, first.y, "common.x_invalid", "дробный x");
        await destroy(first.x, "a", "common.y_invalid", "y не число");
        await destroy(capital.x + 1000, capital.y + 1000, "grid.cell_not_found", "несуществующая клетка");
        await destroy(otherCapital.x, otherCapital.y, "grid.cell_not_own", "чужая клетка");
        await destroy(capital.x, capital.y, "build.capital_protected", "столицу нельзя удалить");

        await setUserState(admin, context.user.id, { energy: 0 });
        await destroy(first.x, first.y, "common.not_enough_energy", "нет энергии");
        await setUserState(admin, context.user.id, { energy: 40 });
        await requestOk(connection, "grid_destroy", { x: first.x, y: first.y }, "удаление клетки");
        assertEqual(await findCell(admin, first.x, first.y), null, "клетка удалена");
        const state = await getState(connection);
        assertEqual(state.count_cells, 4, "клеток стало 4");
        assertEqual(state.energy, 39, "удаление стоит 1 энергию");
        assertOk(typeof state.cell_remove_at === "number", "запомнено время удаления");
        await destroy(second.x, second.y, "grid.cell_remove_cooldown", "повторное удаление без задержки");
    } finally {
        await finishUser(context);
        await finishUser(other);
    }
});

test("grid: восстание на захваченной клетке", async () => {
    const context = await createRichUser(RICH);
    const invader = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        const { free } = await spawnCells(admin, context.user.id);
        const [first, second] = free;
        const connection = context.connection;
        await setCellState(admin, first.x, first.y, { invader_id: invader.user.id });
        await setUserState(admin, invader.user.id, { captured_territories: 1 });
        const revolt = (x, y, code, label) => expectWsError(connection, "grid_cell_revolt", { x, y }, code, label);
        await revolt(1.5, first.y, "common.x_invalid", "дробный x");
        await revolt(first.x, "a", "common.y_invalid", "y не число");
        await revolt(first.x + 1000, first.y + 1000, "grid.cell_data_not_found", "несуществующая клетка");
        const invaderCapital = (await spawnCells(admin, invader.user.id)).capital;
        await revolt(invaderCapital.x, invaderCapital.y, "grid.cell_not_own", "чужая клетка");
        await revolt(second.x, second.y, "grid.revolt_not_captured", "клетка не захвачена");

        await setUserState(admin, context.user.id, { energy: 31 });
        await revolt(first.x, first.y, "common.not_enough_energy", "восстание требует 32 энергии");
        await setUserState(admin, context.user.id, { energy: 32 });
        await requestOk(connection, "grid_cell_revolt", { x: first.x, y: first.y }, "восстание");
        const cell = await findCell(admin, first.x, first.y);
        assertEqual(cell.invader_id, "NULL", "клетка освобождена");
        assertEqual(cell.user_id, context.user.id, "клетка осталась у владельца");
        assertEqual((await getState(connection)).energy, 0, "списано 32 энергии");
        assertEqual((await getState(invader.connection)).captured_territories, 0, "счётчик захватов оккупанта уменьшен");
        const push = await takeEvent(invader.connection, "mail_new");
        assertEqual(push.data.message_kind, "revolt", "оккупант получил уведомление о восстании");
    } finally {
        await finishUser(context);
        await finishUser(invader);
    }
});