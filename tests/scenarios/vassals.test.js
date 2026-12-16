// tests/scenarios/vassals.test.js
import { test, after } from "node:test";
import {
    createFullUser, finishUser, createRichUser, getAdmin, setUserState, getState, spawnCells,
    placeArmyNear, requestOk, expectWsError, takeEvent, closeAdmin
} from "../lib/fixtures.js";
import { assertOk, assertEqual } from "../lib/assert.js";

after(async () => {
    await closeAdmin();
});

const RICH = {
    money: 5000, limit_money: 20000, wood: 3000, stone: 3000, iron: 3000, gold: 3000, limit_resources: 10000,
    energy: 60, limit_military: 200, limit_squads: 10, protect_until: null
};
const INFANTRY = 0;

test("vassals: список вассалов у игрока без захватов пуст", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const list = await requestOk(context.connection, "vassal_list", {}, "список вассалов");
        assertEqual(list.total, 0, "захваченных территорий нет");
        assertEqual(list.vassals.length, 0, "вассалов нет");
    } finally {
        await finishUser(context);
    }
});

test("vassals: валидация налога", async () => {
    const context = await createFullUser({ spawn: true });
    const other = await createFullUser({ spawn: true });
    try {
        const tax = (vassal_id, value, code, label) => expectWsError(context.connection, "vassal_tax", { vassal_id, tax: value }, code, label);
        await tax(0, 10, "vassals.player_invalid", "id вассала 0");
        await tax("abc", 10, "vassals.player_invalid", "id вассала не число");
        await tax(context.user.id, 10, "vassals.self_tax", "налог самому себе");
        await tax(other.user.id, -1, "vassals.tax_invalid", "отрицательный налог");
        await tax(other.user.id, 21, "vassals.tax_invalid", "налог больше 20");
        await tax(other.user.id, 1.5, "vassals.tax_invalid", "дробный налог");
        await tax(other.user.id, "10", "vassals.tax_invalid", "налог не число");
        await tax(other.user.id, 10, "vassals.not_vassal", "игрок не является вассалом");
    } finally {
        await finishUser(context);
        await finishUser(other);
    }
});

test("vassals: лорд назначает налог вассалу после захвата клетки", async () => {
    const lord = await createRichUser(RICH);
    const vassal = await createFullUser({ spawn: true });
    const outsider = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        await setUserState(admin, vassal.user.id, { protect_until: null });
        const [target] = (await spawnCells(admin, vassal.user.id)).free;
        const slot = await placeArmyNear(admin, lord, target, INFANTRY, 10);
        const outcome = await requestOk(lord.connection, "grid_unit_attack", { x: slot.x, y: slot.y, tx: target.x, ty: target.y }, "захват клетки");
        assertEqual(outcome.captured, true, "клетка вассала захвачена");
        await takeEvent(vassal.connection, "mail_new");
        await takeEvent(lord.connection, "user_get_data");
        await takeEvent(vassal.connection, "user_get_data");

        const list = await requestOk(lord.connection, "vassal_list", {}, "список вассалов");
        assertEqual(list.total, 1, "одна захваченная территория");
        assertEqual(list.vassals.length, 1, "один вассал");
        const row = list.vassals[0];
        assertEqual(row.player_id, vassal.user.id, "id вассала");
        assertEqual(row.username, vassal.credentials.username, "имя вассала");
        assertEqual(row.territories, 1, "одна территория под оккупацией");
        assertEqual(row.tax, 20, "налог по умолчанию");
        assertEqual(row.online, true, "вассал в сети");

        await expectWsError(outsider.connection, "vassal_tax", { vassal_id: vassal.user.id, tax: 10 }, "vassals.not_vassal", "чужой вассал");
        await setUserState(admin, lord.user.id, { energy: 40 });
        await requestOk(lord.connection, "vassal_tax", { vassal_id: vassal.user.id, tax: 10 }, "налог 10");
        const taxPush = await takeEvent(lord.connection, "user_get_data");
        assertEqual(taxPush.type, "user_get_data", "смена налога пушит обновление данных игрока");
        assertEqual((await getState(lord.connection)).energy, 39, "смена налога стоит 1 энергию");
        assertEqual((await requestOk(lord.connection, "vassal_list", {}, "список вассалов")).vassals[0].tax, 10, "налог сохранён");
        await requestOk(lord.connection, "vassal_tax", { vassal_id: vassal.user.id, tax: 10 }, "налог 10 повторно");
        assertEqual((await getState(lord.connection)).energy, 39, "тот же налог не списывает энергию");
        await requestOk(lord.connection, "vassal_tax", { vassal_id: vassal.user.id, tax: 0 }, "налог 0");
        assertEqual((await requestOk(lord.connection, "vassal_list", {}, "список вассалов")).vassals[0].tax, 0, "нулевой налог сохранён");
        await requestOk(lord.connection, "vassal_tax", { vassal_id: vassal.user.id, tax: 20 }, "налог 20");
        assertEqual((await requestOk(lord.connection, "vassal_list", {}, "список вассалов")).vassals[0].tax, 20, "максимальный налог сохранён");
        assertEqual((await getState(lord.connection)).energy, 37, "три смены налога списали 3 энергии");
        await setUserState(admin, lord.user.id, { energy: 0 });
        await expectWsError(lord.connection, "vassal_tax", { vassal_id: vassal.user.id, tax: 15 }, "common.not_enough_energy", "без энергии налог не меняется");
        assertEqual((await requestOk(lord.connection, "vassal_list", {}, "список вассалов")).vassals[0].tax, 20, "налог прежний при нехватке энергии");

        await setUserState(admin, vassal.user.id, { energy: 72 });
        await requestOk(vassal.connection, "grid_cell_revolt", { x: target.x, y: target.y }, "восстание вассала");
        assertEqual((await getState(vassal.connection)).energy, 0, "восстание стоило 72 энергии");
        const freed = await requestOk(lord.connection, "vassal_list", {}, "список вассалов после восстания");
        assertEqual(freed.total, 0, "захваченных территорий не осталось");
        assertEqual(freed.vassals.length, 0, "вассалов не осталось");
        await expectWsError(lord.connection, "vassal_tax", { vassal_id: vassal.user.id, tax: 10 }, "vassals.not_vassal", "вассал освободился");
        await takeEvent(lord.connection, "mail_new");
    } finally {
        await finishUser(lord);
        await finishUser(vassal);
        await finishUser(outsider);
    }
});