// tests/scenarios/market.test.js
import { test, after } from "node:test";
import { createFullUser, finishUser, createRichUser, getAdmin, setUserState, getState, closeAdmin } from "../lib/fixtures.js";
import { assertOk, assertWsError, assertEqual } from "../lib/assert.js";

after(async () => {
    await closeAdmin();
});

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

test("market: валидация параметров при создании лота", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const connection = context.connection;
        assertWsError(await connection.request("market_create", { resource: "money", amount: 1, price: 1 }), "market.resource_invalid", "ресурс money нельзя выставить");
        assertWsError(await connection.request("market_create", { resource: 123, amount: 1, price: 1 }), "market.resource_invalid", "ресурс не строка");
        assertWsError(await connection.request("market_create", { resource: "wood", amount: 0, price: 1 }), "market.amount_invalid", "amount 0");
        assertWsError(await connection.request("market_create", { resource: "wood", amount: 1000000001, price: 1 }), "market.amount_invalid", "amount больше 1e9");
        assertWsError(await connection.request("market_create", { resource: "wood", amount: 1, price: 0 }), "market.price_invalid", "price 0");
        assertWsError(await connection.request("market_create", { resource: "wood", amount: 1, price: 1000001 }), "market.price_invalid", "price больше 1e6");
        assertWsError(await connection.request("market_create", { resource: "wood", amount: 1, price: 1 }), "common.not_enough_resources", "нет дерева для выставления");
    } finally {
        await finishUser(context);
    }
});

test("market: сумма лота не может превышать лимит монет продавца", async () => {
    const context = await createRichUser({ wood: 100, limit_resources: 500, money: 0, limit_money: 100 });
    try {
        const connection = context.connection;
        assertWsError(await connection.request("market_create", { resource: "wood", amount: 100, price: 10 }), "market.lot_too_expensive", "сумма лота больше лимита монет");
        const created = await connection.request("market_create", { resource: "wood", amount: 100, price: 1 });
        assertOk(!created.error, `market_create: ${created.error}`);
        const my = await connection.request("market_my");
        assertEqual(my.data.length, 1, "лот появился в моих лотах");
        assertEqual(my.data[0].price, 1, "цена лота");
        assertEqual(my.data[0].amount, 100, "количество в лоте");
        assertEqual(my.data[0].resource_id, 0, "id ресурса дерева");
    } finally {
        await finishUser(context);
    }
});

test("market: продавец выставляет лот, покупатель выкупает его частями", async () => {
    const seller = await createRichUser({ wood: 100, limit_resources: 500, money: 0, limit_money: 1000, energy: 10 });
    const buyer = await createRichUser({ wood: 0, limit_resources: 500, money: 1000, limit_money: 5000, energy: 10 });
    try {
        const created = await seller.connection.request("market_create", { resource: "wood", amount: 10, price: 5 });
        assertOk(!created.error, `market_create: ${created.error}`);
        const lotId = created.data;
        assertEqual(typeof lotId, "number", "id лота — число");

        const my = await seller.connection.request("market_my");
        assertEqual(my.data.length, 1, "лот в списке моих лотов");
        assertEqual(my.data[0].id, lotId, "id лота в моих лотах");
        assertEqual(my.data[0].resource_id, 0, "ресурс лота");
        assertEqual(my.data[0].price, 5, "цена лота");
        assertEqual(my.data[0].amount, 10, "количество лота");

        const list = await buyer.connection.request("market_list", { resource: "wood" });
        const row = list.data.find((lot) => lot.id === lotId);
        assertOk(row !== undefined, "лот виден покупателю в общем списке");
        assertEqual(row.seller_id, seller.user.id, "продавец лота");
        assertEqual(row.username, seller.credentials.username, "имя продавца");
        const cheaper = await buyer.connection.request("market_list", { resource: "wood", max_price: 4 });
        assertOk(!cheaper.data.some((lot) => lot.id === lotId), "лот дороже max_price не попадает в список");

        const sellerBefore = await getState(seller.connection, "продавец до продажи");
        assertEqual(sellerBefore.wood, 90, "дерево списано при выставлении");
        assertEqual(sellerBefore.energy, 10, "выставление лота не тратит энергию");

        const part = await buyer.connection.request("market_buy", { lot_id: lotId, amount: 4 });
        assertOk(!part.error, `market_buy: ${part.error}`);
        assertEqual(part.data, 6, "остаток лота после частичной покупки");
        const buyerState = await getState(buyer.connection, "покупатель после части");
        assertEqual(buyerState.wood, 4, "покупатель получил дерево");
        assertEqual(buyerState.money, 980, "покупатель заплатил полную сумму");
        assertEqual(buyerState.energy, 9, "покупка стоит 1 энергию");
        const sellerState = await getState(seller.connection, "продавец после части");
        assertEqual(sellerState.money, 16, "продавец получает 80% от суммы");
        assertEqual(sellerState.wood, 90, "дерево остаётся в лоте");
        assertEqual(sellerState.energy, 10, "энергия продавца не тратится");

        const rest = await buyer.connection.request("market_buy", { lot_id: lotId, amount: 6 });
        assertOk(!rest.error, `market_buy: ${rest.error}`);
        assertEqual(rest.data, 0, "лот выкуплен полностью");
        const sellerAfter = await getState(seller.connection, "продавец после выкупа");
        assertEqual(sellerAfter.money, 40, "продавец получил 80% за весь лот");
        const buyerAfter = await getState(buyer.connection, "покупатель после выкупа");
        assertEqual(buyerAfter.wood, 10, "покупатель получил весь лот");
        assertEqual(buyerAfter.money, 950, "покупатель заплатил за весь лот");
        const myAfter = await seller.connection.request("market_my");
        assertEqual(myAfter.data.length, 0, "выкупленный лот исчез из моих лотов");
        const listAfter = await buyer.connection.request("market_list", { resource: "wood" });
        assertOk(!listAfter.data.some((lot) => lot.id === lotId), "выкупленный лот исчез из общего списка");
        assertWsError(await buyer.connection.request("market_buy", { lot_id: lotId, amount: 1 }), "market.lot_not_found", "повторная покупка выкупленного лота");
    } finally {
        await finishUser(seller);
        await finishUser(buyer);
    }
});

test("market: ошибки при покупке лота", async () => {
    const seller = await createRichUser({ wood: 50, limit_resources: 500, energy: 10 });
    const buyer = await createRichUser({ wood: 0, limit_resources: 500, money: 1000, limit_money: 5000, energy: 10 });
    try {
        const admin = await getAdmin();
        const created = await seller.connection.request("market_create", { resource: "wood", amount: 10, price: 5 });
        const lotId = created.data;
        const connection = buyer.connection;
        assertWsError(await seller.connection.request("market_buy", { lot_id: lotId, amount: 1 }), "market.self_buy", "покупка собственного лота");
        assertWsError(await connection.request("market_buy", { lot_id: 0, amount: 1 }), "market.lot_invalid", "id лота 0");
        assertWsError(await connection.request("market_buy", { lot_id: lotId, amount: 0 }), "market.amount_invalid", "количество 0");
        assertWsError(await connection.request("market_buy", { lot_id: lotId, amount: 11 }), "market.lot_amount", "запрошено больше, чем есть в лоте");
        assertWsError(await connection.request("market_buy", { lot_id: 99999999, amount: 1 }), "market.lot_not_found", "несуществующий лот");

        await setUserState(admin, buyer.user.id, { energy: 0 });
        assertWsError(await connection.request("market_buy", { lot_id: lotId, amount: 1 }), "common.not_enough_energy", "нет энергии");

        await setUserState(admin, buyer.user.id, { energy: 10, money: 1 });
        assertWsError(await connection.request("market_buy", { lot_id: lotId, amount: 1 }), "common.not_enough_resources", "не хватает монет");

        await setUserState(admin, buyer.user.id, { money: 1000, wood: 95, limit_resources: 100 });
        assertWsError(await connection.request("market_buy", { lot_id: lotId, amount: 10 }), "market.warehouse_full", "товар не помещается на склад");

        const state = await getState(connection, "покупатель после отказов");
        assertEqual(state.money, 1000, "монеты не списаны при отказах");
        assertEqual(state.wood, 95, "ресурс не начислен при отказах");
        assertEqual(state.energy, 10, "энергия не списана при отказах");
        const sellerState = await getState(seller.connection, "продавец после отказов");
        assertEqual(sellerState.wood, 40, "ресурс продавца не изменился");
    } finally {
        await finishUser(seller);
        await finishUser(buyer);
    }
});

test("market: отмена лота возвращает 80% ресурса", async () => {
    const seller = await createRichUser({ wood: 100, limit_resources: 500, energy: 10 });
    const other = await createRichUser({ wood: 0, limit_resources: 500, energy: 10 });
    try {
        const admin = await getAdmin();
        const connection = seller.connection;
        const created = await connection.request("market_create", { resource: "wood", amount: 10, price: 5 });
        const lotId = created.data;
        assertWsError(await other.connection.request("market_cancel", { lot_id: lotId }), "market.cancel_not_own", "отмена чужого лота");
        assertWsError(await connection.request("market_cancel", { lot_id: 0 }), "market.lot_invalid", "id лота 0");
        assertWsError(await connection.request("market_cancel", { lot_id: 99999999 }), "market.lot_not_found", "несуществующий лот");

        const cancelled = await connection.request("market_cancel", { lot_id: lotId });
        assertOk(!cancelled.error, `market_cancel: ${cancelled.error}`);
        assertEqual(cancelled.data, 8, "возврат 80% ресурса");
        const state = await getState(connection, "продавец после отмены");
        assertEqual(state.wood, 98, "ресурс возвращён");
        assertEqual(state.energy, 9, "отмена стоит 1 энергию");
        const my = await connection.request("market_my");
        assertEqual(my.data.length, 0, "лот удалён после отмены");
        assertWsError(await connection.request("market_cancel", { lot_id: lotId }), "market.lot_not_found", "повторная отмена");

        const second = await connection.request("market_create", { resource: "wood", amount: 10, price: 5 });
        await setUserState(admin, seller.user.id, { energy: 0 });
        assertWsError(await connection.request("market_cancel", { lot_id: second.data }), "common.not_enough_energy", "нет энергии на отмену");

        await setUserState(admin, seller.user.id, { energy: 10, wood: 93, limit_resources: 100 });
        assertWsError(await connection.request("market_cancel", { lot_id: second.data }), "market.warehouse_full", "возврат не помещается на склад");
    } finally {
        await finishUser(seller);
        await finishUser(other);
    }
});

test("market: мгновенная продажа ресурсов государству", async () => {
    const context = await createRichUser({ wood: 0, stone: 0, iron: 0, gold: 0, money: 0, limit_money: 1000, energy: 10 });
    try {
        const admin = await getAdmin();
        const connection = context.connection;
        const empty = { wood: 0, stone: 0, iron: 0, gold: 0 };
        assertWsError(await connection.request("market_instant_sell", empty), "market.nothing_to_sell", "нечего продавать");
        assertWsError(await connection.request("market_instant_sell", { ...empty, wood: -1 }), "market.amount_invalid", "отрицательное количество");
        assertWsError(await connection.request("market_instant_sell", { ...empty, stone: 1.5 }), "market.amount_invalid", "дробное количество");

        await setUserState(admin, context.user.id, { wood: 10, stone: 4, iron: 2, gold: 1 });
        const sold = await connection.request("market_instant_sell", { wood: 10, stone: 4, iron: 2, gold: 1 });
        assertOk(!sold.error, `market_instant_sell: ${sold.error}`);
        assertEqual(sold.data, 26, "заработок по государственным ценам");
        const state = await getState(connection, "после продажи");
        assertEqual(state.money, 26, "монеты начислены");
        assertEqual(state.wood, 0, "дерево продано");
        assertEqual(state.stone, 0, "камень продан");
        assertEqual(state.iron, 0, "железо продано");
        assertEqual(state.gold, 0, "золото продано");
        assertEqual(state.energy, 9, "продажа стоит 1 энергию");

        await setUserState(admin, context.user.id, { wood: 5 });
        const partial = await connection.request("market_instant_sell", { wood: 5 });
        assertOk(!partial.error, `market_instant_sell: ${partial.error}`);
        assertEqual(partial.data, 5, "пропущенные ресурсы считаются нулевыми");
        assertEqual((await getState(connection, "после частичной продажи")).stone, 0, "камень не тронут при продаже только дерева");

        await setUserState(admin, context.user.id, { money: 99.1, limit_money: 100, wood: 10, energy: 10 });
        const lastCoin = await connection.request("market_instant_sell", { ...empty, wood: 1 });
        assertOk(!lastCoin.error, `market_instant_sell: ${lastCoin.error}`);
        assertEqual(lastCoin.data, 1, "продажа одной монеты закрывает дробный остаток");
        const closed = await getState(connection, "после продажи на границе лимита");
        assertOk(closed.money > 100 && closed.money < 101, "монеты начислены поверх дробного остатка");

        await setUserState(admin, context.user.id, { money: 99.1, wood: 10, energy: 10 });
        assertWsError(await connection.request("market_instant_sell", { ...empty, wood: 2 }), "market.money_limit", "превышен лимит монет");

        await setUserState(admin, context.user.id, { money: 0, wood: 0 });
        assertWsError(await connection.request("market_instant_sell", { ...empty, wood: 5 }), "common.not_enough_resources", "нет ресурса для продажи");

        await setUserState(admin, context.user.id, { wood: 10, energy: 0 });
        assertWsError(await connection.request("market_instant_sell", { ...empty, wood: 5 }), "common.not_enough_energy", "нет энергии на продажу");
    } finally {
        await finishUser(context);
    }
});

test("market: одновременные заявки на покупку одного лота списывают ресурс один раз", async () => {
    const seller = await createRichUser({ wood: 10, limit_resources: 500, money: 0, limit_money: 1000 });
    const buyer = await createRichUser({ wood: 0, limit_resources: 500, money: 1000, limit_money: 5000, energy: 10 });
    try {
        const created = await seller.connection.request("market_create", { resource: "wood", amount: 10, price: 5 });
        const lotId = created.data;
        const results = await Promise.all([
            buyer.connection.request("market_buy", { lot_id: lotId, amount: 10 }),
            buyer.connection.request("market_buy", { lot_id: lotId, amount: 10 })
        ]);
        const success = results.filter((item) => !item.error);
        assertEqual(success.length, 1, "успешна ровно одна заявка");
        assertEqual(success[0].data, 0, "лот выкуплен успешной заявкой");
        const failed = results.find((item) => item.error);
        assertWsError(failed, "market.lot_not_found", "вторая заявка отклонена");
        const buyerState = await getState(buyer.connection, "покупатель после гонки");
        assertEqual(buyerState.money, 950, "монеты списаны один раз");
        assertEqual(buyerState.wood, 10, "ресурс начислен один раз");
        assertEqual(buyerState.energy, 9, "энергия списана один раз");
        const sellerState = await getState(seller.connection, "продавец после гонки");
        assertEqual(sellerState.money, 40, "продавец получил 80% один раз");
    } finally {
        await finishUser(seller);
        await finishUser(buyer);
    }
});