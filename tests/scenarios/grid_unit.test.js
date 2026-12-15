// tests/scenarios/grid_unit.test.js
import { test, after } from "node:test";
import {
    createFullUser, finishUser, createRichUser, getAdmin, setCellState, setUserState, getState, spawnCells, findCell,
    userCells, clearTimers, moveCell, freeSlotNear, setArmy, placeArmyNear, requestOk, expectWsError, takeEvent, uniqueName, closeAdmin
} from "../lib/fixtures.js";
import { assertOk, assertEqual } from "../lib/assert.js";

after(async () => {
    await closeAdmin();
});

const RICH = {
    money: 5000, limit_money: 20000, wood: 3000, stone: 3000, iron: 3000, gold: 3000, limit_resources: 10000,
    energy: 40, limit_military: 200, limit_squads: 10
};
const INFANTRY = 0, TANK = 1, ARTILLERY = 2;
const BARRACKS = 9;
const ORTHO = [[1, 0], [-1, 0], [0, 1], [0, -1]];
const nowSeconds = () => Math.floor(Date.now() / 1000);

const missingAround = async (admin, cell, directions) => {
    for (const [dx, dy] of directions) {
        const x = Number(cell.x) + dx;
        const y = Number(cell.y) + dy;
        if ((await findCell(admin, x, y)) === null) return { x, y };
    }
    return null;
};

test("grid_unit: покупка юнита в казарме", async () => {
    const context = await createRichUser(RICH);
    const other = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        const { capital, free } = await spawnCells(admin, context.user.id);
        const [barracksCell, plainCell] = free;
        const connection = context.connection;
        const userId = context.user.id;
        await requestOk(connection, "grid_build_buy", { x: barracksCell.x, y: barracksCell.y, build_type: BARRACKS }, "строительство казармы");
        const barracks = await findCell(admin, barracksCell.x, barracksCell.y);
        const buildRemaining = Number(barracks.build_timer) - nowSeconds();
        assertOk(buildRemaining >= 710 && buildRemaining <= 720, "военное здание строится 12 минут");
        const buy = (x, y, army_type, army_count, code, label) => expectWsError(connection, "grid_unit_buy", { x, y, army_type, army_count }, code, label);
        await buy(1.5, barracksCell.y, INFANTRY, 1, "common.x_invalid", "дробный x");
        await buy(barracksCell.x, "a", INFANTRY, 1, "common.y_invalid", "y не число");
        await buy(barracksCell.x, barracksCell.y, "0", 1, "unit.army_type_invalid", "тип армии не число");
        await buy(barracksCell.x, barracksCell.y, -1, 1, "unit.army_type_invalid", "отрицательный тип армии");
        await buy(barracksCell.x, barracksCell.y, INFANTRY, 0, "unit.count_invalid", "количество 0");
        await buy(barracksCell.x, barracksCell.y, INFANTRY, 1.5, "unit.count_invalid", "дробное количество");
        const otherCapital = (await spawnCells(admin, other.user.id)).capital;
        await buy(otherCapital.x, otherCapital.y, INFANTRY, 1, "grid.cell_not_own", "чужая клетка");
        await buy(capital.x + 1000, capital.y + 1000, INFANTRY, 1, "grid.cell_data_not_found", "несуществующая клетка");
        await buy(plainCell.x, plainCell.y, INFANTRY, 1, "unit.produce_forbidden", "нет производящего здания");
        await buy(barracksCell.x, barracksCell.y, INFANTRY, 5, "build.cell_locked", "казарма ещё строится");

        await clearTimers(admin, barracksCell);
        await buy(capital.x, capital.y, INFANTRY, 1, "unit.army_exists", "в столице армия другого типа");
        await buy(barracksCell.x, barracksCell.y, TANK, 1, "unit.produce_forbidden", "казарма не производит танки");
        await buy(barracksCell.x, barracksCell.y, 7, 1, "unit.produce_forbidden", "неизвестный тип армии");
        await buy(barracksCell.x, barracksCell.y, INFANTRY, 6, "unit.batch_exceeded", "больше партии казармы");
        await setUserState(admin, userId, { limit_military: 0 });
        await buy(barracksCell.x, barracksCell.y, INFANTRY, 5, "unit.limit_reached", "нет военных мест");
        await setUserState(admin, userId, { limit_military: 200, energy: 0 });
        await buy(barracksCell.x, barracksCell.y, INFANTRY, 5, "common.not_enough_energy", "нет энергии");
        await setUserState(admin, userId, { energy: 40, money: 0 });
        await buy(barracksCell.x, barracksCell.y, INFANTRY, 5, "common.not_enough_resources", "нет денег");
        await setUserState(admin, userId, { money: 5000, limit_squads: 1 });
        await buy(barracksCell.x, barracksCell.y, INFANTRY, 5, "unit.squads_limit", "лимит отрядов");

        await setUserState(admin, userId, { limit_squads: 10 });
        const before = await getState(connection);
        await requestOk(connection, "grid_unit_buy", { x: barracksCell.x, y: barracksCell.y, army_type: INFANTRY, army_count: 5 }, "покупка пехоты");
        let cell = await findCell(admin, barracksCell.x, barracksCell.y);
        assertEqual(cell.army_id, userId, "владелец армии");
        assertEqual(cell.army_type, INFANTRY, "тип армии");
        assertEqual(cell.army_count, 5, "размер армии");
        assertOk(Number(cell.unit_timer) > nowSeconds(), "армия отправлена на обучение");
        const unitRemaining = Number(cell.unit_timer) - nowSeconds();
        assertOk(unitRemaining >= 530 && unitRemaining <= 540, "кулдаун юнитов 9 минут");
        let state = await getState(connection);
        assertEqual(state.money, before.money - 459, "списана цена пяти пехотинцев с наценкой роста");
        assertEqual(state.wood, before.wood, "найм пехоты не тратит дерево");
        assertEqual(state.energy, before.energy - 1, "покупка стоит 1 энергию");
        assertEqual(state.count_unit, 5, "счётчик пехоты");
        assertEqual(state.military, before.military + 5, "пехота занимает военные места");
        assertEqual(state.count_squads, before.count_squads + 1, "новый отряд");

        await buy(barracksCell.x, barracksCell.y, INFANTRY, 1, "unit.busy", "армия только что куплена");
        await clearTimers(admin, barracksCell);
        await buy(barracksCell.x, barracksCell.y, TANK, 1, "unit.army_exists", "в казарме армия другого типа");
        await requestOk(connection, "grid_unit_buy", { x: barracksCell.x, y: barracksCell.y, army_type: INFANTRY, army_count: 3 }, "докупка пехоты");
        cell = await findCell(admin, barracksCell.x, barracksCell.y);
        assertEqual(cell.army_count, 8, "новая партия присоединилась к армии");
        state = await getState(connection);
        assertEqual(state.count_unit, 8, "счётчик пехоты после докупки");
        assertEqual(state.count_squads, before.count_squads + 1, "отрядов не прибавилось при слиянии");
    } finally {
        await finishUser(context);
        await finishUser(other);
    }
});

test("grid_unit: перемещение армии", async () => {
    const context = await createRichUser(RICH);
    const other = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        const { capital, free } = await spawnCells(admin, context.user.id);
        const [first, second, third] = free;
        const connection = context.connection;
        const userId = context.user.id;
        const start = await getState(connection);
        assertEqual(start.count_tank, 1, "танк после спавна учтён");
        assertEqual(start.military, 6, "танк занимает 6 военных мест");
        assertEqual(start.count_squads, 1, "после спавна один отряд");
        const otherCapital = (await spawnCells(admin, other.user.id)).capital;
        const move = (x, y, tx, ty, code, label) => expectWsError(connection, "grid_unit_move", { x, y, tx, ty }, code, label);
        await move(1.5, capital.y, first.x, first.y, "common.x_invalid", "дробный x");
        await move(capital.x, "a", first.x, first.y, "common.y_invalid", "y не число");
        await move(capital.x, capital.y, 1.5, first.y, "common.x_invalid", "дробный tx");
        await move(capital.x, capital.y, first.x, "b", "common.y_invalid", "ty не число");
        await move(capital.x, capital.y, capital.x, capital.y, "unit.move_self", "перемещение в ту же клетку");
        await move(third.x, third.y, first.x, first.y, "unit.not_found", "в клетке нет армии");
        await move(otherCapital.x, otherCapital.y, first.x, first.y, "unit.not_own", "чужая армия");
        await move(capital.x, capital.y, capital.x + 10, capital.y + 10, "unit.move_range", "за пределами хода танка");

        const empty = await missingAround(admin, capital, [[2, 0], [-2, 0], [0, 2], [0, -2], [1, 1], [-1, -1], [1, -1], [-1, 1]]);
        assertOk(empty !== null, "есть свободная клетка в радиусе хода танка");
        await move(capital.x, capital.y, empty.x, empty.y, "grid.cell_not_found", "целевая клетка не существует");
        const otherFree = (await spawnCells(admin, other.user.id)).free[0];
        await moveCell(admin, otherFree, empty);
        await move(capital.x, capital.y, empty.x, empty.y, "unit.move_forbidden", "чужая территория");

        await setUserState(admin, userId, { energy: 0 });
        await move(capital.x, capital.y, first.x, first.y, "common.not_enough_energy", "нет энергии");
        await setUserState(admin, userId, { energy: 40 });
        await setArmy(admin, first, userId, INFANTRY, 2);
        await move(capital.x, capital.y, first.x, first.y, "unit.army_exists", "в целевой клетке армия другого типа");
        await setArmy(admin, first, null);

        await requestOk(connection, "grid_unit_move", { x: capital.x, y: capital.y, tx: first.x, ty: first.y }, "перемещение танка");
        let cell = await findCell(admin, capital.x, capital.y);
        assertEqual(cell.army_type, "NULL", "столица освободилась от армии");
        cell = await findCell(admin, first.x, first.y);
        assertEqual(cell.army_id, userId, "танк принадлежит игроку");
        assertEqual(cell.army_type, TANK, "тип армии на новой клетке");
        assertEqual(cell.army_count, 1, "размер армии на новой клетке");
        assertOk(Number(cell.unit_timer) > nowSeconds(), "после хода армия занята");
        assertEqual((await getState(connection)).energy, 39, "перемещение стоит 1 энергию");
        await move(capital.x, capital.y, second.x, second.y, "unit.not_found", "из опустевшей столицы нечего двигать");
        await move(first.x, first.y, second.x, second.y, "unit.busy", "армия только что двигалась");

        await clearTimers(admin, first);
        await setArmy(admin, second, userId, TANK, 3);
        await requestOk(connection, "grid_unit_move", { x: first.x, y: first.y, tx: second.x, ty: second.y }, "слияние армий");
        assertEqual((await findCell(admin, first.x, first.y)).army_type, "NULL", "клетка отправления освободилась");
        cell = await findCell(admin, second.x, second.y);
        assertEqual(cell.army_count, 4, "армии объединились");
        assertEqual((await getState(connection)).count_tank, 4, "счётчик танков не изменился при слиянии");
    } finally {
        await finishUser(context);
        await finishUser(other);
    }
});

test("grid_unit: разделение армии", async () => {
    const context = await createRichUser(RICH);
    try {
        const admin = await getAdmin();
        const { capital, free } = await spawnCells(admin, context.user.id);
        const [first] = free;
        const connection = context.connection;
        const userId = context.user.id;
        await setArmy(admin, capital, userId, TANK, 5);
        const split = (x, y, amount, code, label) => expectWsError(connection, "grid_unit_split", { x, y, amount }, code, label);
        await split(1.5, capital.y, 1, "common.x_invalid", "дробный x");
        await split(capital.x, "a", 1, "common.y_invalid", "y не число");
        await split(capital.x, capital.y, 0, "unit.count_invalid", "количество 0");
        await split(first.x, first.y, 1, "unit.not_found", "в клетке нет армии");
        await setUserState(admin, userId, { limit_squads: 1 });
        await split(capital.x, capital.y, 2, "unit.squads_limit", "лимит отрядов");
        await setUserState(admin, userId, { limit_squads: 10, energy: 0 });
        await split(capital.x, capital.y, 2, "common.not_enough_energy", "нет энергии");
        await setUserState(admin, userId, { energy: 40 });
        await split(capital.x, capital.y, 5, "unit.split_too_many", "нельзя отделить всю армию");

        await requestOk(connection, "grid_unit_split", { x: capital.x, y: capital.y, amount: 2 }, "разделение армии");
        let cell = await findCell(admin, capital.x, capital.y);
        assertEqual(cell.army_count, 3, "в столице осталась часть армии");
        assertOk(Number(cell.unit_timer) > nowSeconds(), "столица занята после разделения");
        const detached = (await userCells(admin, userId))
            .find((row) => row.army_type === TANK && !(Number(row.x) === Number(capital.x) && Number(row.y) === Number(capital.y)));
        assertOk(detached !== undefined, "отделённый отряд появился на соседней клетке");
        assertEqual(detached.army_id, userId, "отделённый отряд принадлежит игроку");
        assertEqual(Number(detached.army_count), 2, "размер отделённого отряда");
        assertOk(Number(detached.unit_timer) > nowSeconds(), "отделённый отряд занят");
        const state = await getState(connection);
        assertEqual(state.count_tank, 5, "число танков не изменилось");
        assertEqual(state.count_squads, 2, "стало два отряда");
        assertEqual(state.energy, 39, "разделение стоит 1 энергию");
        await split(capital.x, capital.y, 1, "unit.busy", "армия только что разделена");

        await clearTimers(admin, capital);
        await clearTimers(admin, detached);
        await requestOk(connection, "grid_unit_move", { x: detached.x, y: detached.y, tx: capital.x, ty: capital.y }, "возврат отряда");
        assertEqual(Number((await findCell(admin, capital.x, capital.y)).army_count), 5, "отряд вернулся в столицу");
        assertEqual((await getState(connection)).count_squads, 1, "снова один отряд");
    } finally {
        await finishUser(context);
    }
});

test("grid_unit: атака соседней клетки завершается захватом", async () => {
    const attacker = await createRichUser(RICH);
    const defender = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        const defenderCells = await spawnCells(admin, defender.user.id);
        const [target] = defenderCells.free;
        const slot = await placeArmyNear(admin, attacker, target, INFANTRY, 10);
        const connection = attacker.connection;
        const idle = (await spawnCells(admin, attacker.user.id)).free.find((cell) => cell.army_type === "NULL");
        const attack = (x, y, tx, ty, code, label) => expectWsError(connection, "grid_unit_attack", { x, y, tx, ty }, code, label);
        await attack(1.5, slot.y, target.x, target.y, "common.x_invalid", "дробный x");
        await attack(slot.x, "a", target.x, target.y, "common.y_invalid", "y не число");
        await attack(slot.x, slot.y, 1.5, target.y, "common.x_invalid", "дробный tx");
        await attack(slot.x, slot.y, target.x, "b", "common.y_invalid", "ty не число");
        await attack(slot.x, slot.y, slot.x, slot.y, "unit.attack_own", "атака на свою позицию");
        await attack(slot.x, slot.y, target.x, target.y, "unit.attack_protected_self", "защищённый новичок не атакует");
        await setUserState(admin, attacker.user.id, { protect_until: null });
        await attack(slot.x, slot.y, target.x, target.y, "unit.attack_protected", "защита новичка у цели");
        await setUserState(admin, defender.user.id, { protect_until: null });
        await attack(idle.x, idle.y, target.x, target.y, "unit.not_found", "в клетке нет армии");
        await attack(defenderCells.capital.x, defenderCells.capital.y, target.x, target.y, "unit.not_own", "чужая армия");
        await attack(slot.x, slot.y, slot.x + 10, slot.y + 10, "unit.attack_range", "цель за пределами дальности");
        const missing = await missingAround(admin, slot, ORTHO);
        assertOk(missing !== null, "рядом есть несуществующая клетка");
        await attack(slot.x, slot.y, missing.x, missing.y, "grid.cell_not_found", "целевая клетка не существует");
        await setCellState(admin, slot.x, slot.y, { unit_timer: nowSeconds() + 3600 });
        await attack(slot.x, slot.y, target.x, target.y, "unit.busy", "армия занята");
        await clearTimers(admin, slot);
        await setUserState(admin, attacker.user.id, { energy: 0 });
        await attack(slot.x, slot.y, target.x, target.y, "common.not_enough_energy", "нет энергии");
        await setUserState(admin, attacker.user.id, { energy: 20, wood: 0 });
        await attack(slot.x, slot.y, target.x, target.y, "common.not_enough_resources", "нет дерева на снаряды");
        await setUserState(admin, attacker.user.id, { wood: 3000 });

        const woodBefore = (await getState(connection)).wood;
        const outcome = await requestOk(connection, "grid_unit_attack", { x: slot.x, y: slot.y, tx: target.x, ty: target.y }, "атака на клетку");
        assertEqual((await getState(connection)).wood, woodBefore - 10, "каждый пехотинец тратит 1 дерева на атаку");
        assertEqual(outcome.captured, true, "клетка захвачена");
        assertEqual(outcome.cell_removed, false, "клетка не удалена");
        let cell = await findCell(admin, target.x, target.y);
        assertEqual(Number(cell.user_id), defender.user.id, "владелец клетки не изменился");
        assertEqual(Number(cell.invader_id), attacker.user.id, "клетка под оккупацией");
        assertEqual(Number(cell.army_id), attacker.user.id, "армия атакующего вошла в клетку");
        assertEqual(cell.army_type, INFANTRY, "тип армии в захваченной клетке");
        assertEqual(Number(cell.army_count), 9, "атакующий потерял одного пехотинца на защиту клетки");
        assertOk(Number(cell.unit_timer) > nowSeconds(), "армия занята после захвата");
        cell = await findCell(admin, slot.x, slot.y);
        assertEqual(cell.army_type, "NULL", "клетка отправления освободилась");
        const attackerState = await getState(connection);
        assertEqual(attackerState.captured_territories, 1, "счётчик захваченных территорий");
        assertEqual(attackerState.count_unit, 9, "счётчик пехоты уменьшился на потери");
        assertEqual(attackerState.military, 15, "военные места: танк и пехота минус потери");
        assertEqual(attackerState.energy, 19, "атака стоит 1 энергию");
        const defenderState = await getState(defender.connection);
        assertEqual(defenderState.count_cells, 5, "у защитника осталось 5 клеток");
        const mail = await takeEvent(defender.connection, "mail_new");
        assertEqual(mail.data.message_kind, "attack", "защитник получил уведомление об атаке");
        assertEqual(mail.data.sender_id, attacker.user.id, "нападающий в уведомлении");
        await takeEvent(defender.connection, "user_get_data");
        await takeEvent(connection, "user_get_data");

        await setArmy(admin, target, null);
        await setArmy(admin, slot, attacker.user.id, INFANTRY, 3);
        await attack(slot.x, slot.y, target.x, target.y, "unit.attack_invaded", "повторная атака на уже оккупированную клетку");
    } finally {
        await finishUser(attacker);
        await finishUser(defender);
    }
});

test("grid_unit: бой армий", async () => {
    const attacker = await createRichUser(RICH);
    const defender = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        const [target] = (await spawnCells(admin, defender.user.id)).free;
        await setUserState(admin, defender.user.id, { protect_until: null, limit_military: 200 });
        await setUserState(admin, attacker.user.id, { protect_until: null });
        await setArmy(admin, target, defender.user.id, INFANTRY, 8);
        const slot = await placeArmyNear(admin, attacker, target, INFANTRY, 5);
        const connection = attacker.connection;
        const attack = () => requestOk(connection, "grid_unit_attack", { x: slot.x, y: slot.y, tx: target.x, ty: target.y }, "атака на армию");

        let outcome = await attack();
        assertEqual(outcome.captured, false, "бой не захватывает клетку");
        assertEqual(outcome.cell_removed, false, "клетка не удалена");
        let cell = await findCell(admin, target.x, target.y);
        assertEqual(Number(cell.army_count), 4, "защитник потерял часть армии с учётом защиты клетки");
        assertEqual(Number(cell.army_id), defender.user.id, "защитник удержал клетку");
        cell = await findCell(admin, slot.x, slot.y);
        assertEqual(Number(cell.army_count), 2, "атакующий понёс потери от ответного удара");
        assertEqual((await getState(connection)).count_unit, 2, "счётчик пехоты атакующего");
        let defenderState = await getState(defender.connection);
        assertEqual(defenderState.count_unit, 4, "счётчик пехоты защитника");
        assertEqual(defenderState.military, 10, "военные места защитника: танк и пехота");

        await clearTimers(admin, slot);
        await setArmy(admin, slot, attacker.user.id, INFANTRY, 20);
        outcome = await attack();
        assertEqual(outcome.captured, false, "уничтожение армии не захватывает клетку");
        cell = await findCell(admin, target.x, target.y);
        assertEqual(cell.army_type, "NULL", "армия защитника уничтожена");
        defenderState = await getState(defender.connection);
        assertEqual(defenderState.count_unit, 0, "пехоты у защитника не осталось");
        assertEqual(defenderState.count_squads, 1, "остался только отряд танка в столице");

        await clearTimers(admin, slot);
        outcome = await attack();
        assertEqual(outcome.captured, true, "освободившаяся клетка захвачена");
        cell = await findCell(admin, target.x, target.y);
        assertEqual(Number(cell.army_count), 19, "на захват потерян один пехотинец");
        assertEqual(Number(cell.invader_id), attacker.user.id, "клетка под оккупацией");
    } finally {
        await finishUser(attacker);
        await finishUser(defender);
    }
});

test("grid_unit: клан и пакт запрещают атаку", async () => {
    const attacker = await createRichUser(RICH);
    const defender = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        await setUserState(admin, defender.user.id, { protect_until: null });
        await setUserState(admin, attacker.user.id, { protect_until: null });
        const [target] = (await spawnCells(admin, defender.user.id)).free;
        const slot = await placeArmyNear(admin, attacker, target, INFANTRY, 5);
        const connection = attacker.connection;
        const attack = (code, label) => expectWsError(connection, "grid_unit_attack", { x: slot.x, y: slot.y, tx: target.x, ty: target.y }, code, label);

        const clanId = await requestOk(connection, "clans_create", { name: uniqueName("Clan") }, "создание клана");
        await requestOk(defender.connection, "clans_join", { clan_id: clanId }, "вступление защитника в клан");
        await attack("unit.attack_clan", "атака на соклановца");
        await requestOk(defender.connection, "clans_leave", {}, "выход защитника из клана");

        const requestId = await requestOk(connection, "pact_create", { target_id: defender.user.id, days: 1 }, "заявка на пакт");
        await requestOk(defender.connection, "pact_accept", { pact_id: requestId }, "принятие пакта");
        await attack("unit.attack_pact", "атака по активному пакту");
        const cell = await findCell(admin, target.x, target.y);
        assertEqual(cell.army_type, "NULL", "цель не пострадала от отклонённых атак");
    } finally {
        await finishUser(attacker);
        await finishUser(defender);
    }
});

test("grid_unit: артиллерия не бьёт по пустой столице, танк не атакует пустую клетку", async () => {
    const attacker = await createRichUser(RICH);
    const defender = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        await setUserState(admin, defender.user.id, { protect_until: null });
        await setUserState(admin, attacker.user.id, { protect_until: null });
        const defenderCells = await spawnCells(admin, defender.user.id);
        const { capital } = defenderCells;
        const [target] = defenderCells.free;
        const isGate = (cell) => ORTHO.some(([dx, dy]) => Number(cell.x) === Number(capital.x) + dx && Number(cell.y) === Number(capital.y) + dy);
        const gate = defenderCells.free.find((cell) => cell !== target && isGate(cell));
        const spare = defenderCells.free.find((cell) => cell !== target && cell !== gate);
        assertOk(gate !== undefined && spare !== undefined, "у защитника есть клетка у столицы и запасная клетка");
        const slot = await placeArmyNear(admin, attacker, target, INFANTRY, 5);
        await moveCell(admin, gate, { x: Number(capital.x) + 6, y: Number(capital.y) + 6 });
        await moveCell(admin, slot, { x: Number(gate.x), y: Number(gate.y) });
        const position = { x: Number(gate.x), y: Number(gate.y) };
        const connection = attacker.connection;
        await setArmy(admin, capital, null);
        await setArmy(admin, position, attacker.user.id, ARTILLERY, 1);
        await expectWsError(connection, "grid_unit_attack", { x: position.x, y: position.y, tx: capital.x, ty: capital.y }, "unit.attack_capital", "артиллерия не бьёт по пустой столице");

        const far = await missingAround(admin, position, [[1, 1], [-1, 1], [1, -1], [-1, -1], [2, 0], [0, 2], [0, -2]]);
        assertOk(far !== null, "есть свободная клетка на расстоянии двух от армии");
        await moveCell(admin, spare, far);
        await setArmy(admin, position, attacker.user.id, TANK, 1);
        await expectWsError(connection, "grid_unit_attack", { x: position.x, y: position.y, tx: far.x, ty: far.y }, "unit.attack_empty", "танк не атакует пустую клетку на расстоянии");
    } finally {
        await finishUser(attacker);
        await finishUser(defender);
    }
});


test("grid_unit: защита клетки уменьшает урон в бою", async () => {
    const attacker = await createRichUser(RICH);
    const defender = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        const [target] = (await spawnCells(admin, defender.user.id)).free;
        await setUserState(admin, defender.user.id, { protect_until: null, limit_military: 200 });
        await setUserState(admin, attacker.user.id, { protect_until: null });
        await setArmy(admin, target, defender.user.id, INFANTRY, 25);
        const slot = await placeArmyNear(admin, attacker, target, INFANTRY, 20);
        await setCellState(admin, slot.x, slot.y, { build_type: 7, build_level: 1, build_timer: null });
        const connection = attacker.connection;
        const outcome = await requestOk(connection, "grid_unit_attack", { x: slot.x, y: slot.y, tx: target.x, ty: target.y }, "бой у крепости");
        assertEqual(outcome.captured, false, "бой не захватывает клетку");
        assertEqual(outcome.defense, 1, "защита клетки защитника");
        assertEqual(outcome.counter_defense, 21, "защита клетки атакующего с крепостью");
        let cell = await findCell(admin, target.x, target.y);
        assertEqual(Number(cell.army_count), 6, "урон защитнику уменьшен защитой его клетки");
        cell = await findCell(admin, slot.x, slot.y);
        assertEqual(Number(cell.army_count), 20, "ответный удар погашен защитой клетки атакующего");
        assertEqual((await getState(connection)).count_unit, 20, "пехота атакующего не потеряна");
        await takeEvent(connection, "user_get_data");
        await takeEvent(defender.connection, "user_get_data");
    } finally {
        await finishUser(attacker);
        await finishUser(defender);
    }
});

test("grid_unit: захват склада передаёт часть запасов", async () => {
    const attacker = await createRichUser(RICH);
    const defender = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        await setUserState(admin, defender.user.id, { protect_until: null, wood: 1000, stone: 800, iron: 600, gold: 400 });
        await setUserState(admin, attacker.user.id, { protect_until: null });
        const [target] = (await spawnCells(admin, defender.user.id)).free;
        await setCellState(admin, target.x, target.y, { build_type: 6, build_level: 1, build_timer: null });
        const slot = await placeArmyNear(admin, attacker, target, INFANTRY, 10);
        const outcome = await requestOk(attacker.connection, "grid_unit_attack", { x: slot.x, y: slot.y, tx: target.x, ty: target.y }, "захват склада");
        assertEqual(outcome.captured, true, "клетка захвачена");
        const loot = outcome.plunder;
        assertOk(loot !== undefined, "добыча в ответе");
        assertEqual(loot.wood, 200, "дерево: 20% налога по умолчанию");
        assertEqual(loot.stone, 160, "камень: 20% налога");
        assertEqual(loot.iron, 120, "железо: 20% налога");
        assertEqual(loot.gold, 80, "золото: 20% налога");
        const attackerState = await getState(attacker.connection);
        assertEqual(attackerState.wood, 3190, "дерево зачислено захватчику");
        assertEqual(attackerState.stone, 3160, "камень зачислен захватчику");
        const defenderState = await getState(defender.connection);
        assertEqual(defenderState.wood, 800, "дерево списано у владельца");
        assertEqual(defenderState.gold, 320, "золото списано у владельца");
        await takeEvent(attacker.connection, "user_get_data");
        await takeEvent(defender.connection, "user_get_data");
    } finally {
        await finishUser(attacker);
        await finishUser(defender);
    }
});

test("grid_unit: захват банка передаёт часть монет", async () => {
    const attacker = await createRichUser(RICH);
    const defender = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        await setUserState(admin, defender.user.id, { protect_until: null, money: 1000 });
        await setUserState(admin, attacker.user.id, { protect_until: null });
        const [target] = (await spawnCells(admin, defender.user.id)).free;
        await setCellState(admin, target.x, target.y, { build_type: 5, build_level: 1, build_timer: null });
        const slot = await placeArmyNear(admin, attacker, target, INFANTRY, 10);
        const outcome = await requestOk(attacker.connection, "grid_unit_attack", { x: slot.x, y: slot.y, tx: target.x, ty: target.y }, "захват банка");
        assertEqual(outcome.captured, true, "клетка захвачена");
        assertEqual(outcome.plunder.money, 200, "монеты: 20% налога по умолчанию");
        assertEqual((await getState(attacker.connection)).money, 5200, "монеты зачислены захватчику");
        assertEqual((await getState(defender.connection)).money, 800, "монеты списаны у владельца");
        await takeEvent(attacker.connection, "user_get_data");
        await takeEvent(defender.connection, "user_get_data");
    } finally {
        await finishUser(attacker);
        await finishUser(defender);
    }
});