// tests/scenarios/pacts.test.js
import { test, after } from "node:test";
import {
    createFullUser, finishUser, createRichUser, getAdmin, setUserState, getState, requestOk, expectWsError, takeEvent, closeAdmin
} from "../lib/fixtures.js";
import { assertOk, assertWsError, assertEqual } from "../lib/assert.js";

after(async () => {
    await closeAdmin();
});

const RICH = { energy: 10, money: 1000, limit_money: 5000 };

test("pacts: некорректный получатель пакта", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("pact_create", { target_id: 0, days: 3 });
        assertWsError(response, "pacts.target_invalid", "некорректный получатель");
    } finally {
        await finishUser(context);
    }
});

test("pacts: некорректная длительность пакта", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const peer = await createFullUser({ spawn: true });
        const response = await context.connection.request("pact_create", { target_id: peer.user.id, days: "week" });
        assertOk(response.error !== undefined, "некорректная длительность отклонена");
        await finishUser(peer);
    } finally {
        await finishUser(context);
    }
});

test("pacts: поиск с пустым именем", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("pact_search", { name: "   " });
        assertWsError(response, "pacts.name_invalid", "пустое имя для поиска");
    } finally {
        await finishUser(context);
    }
});

test("pacts: активные пакты", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("pact_active", {});
        assertOk(!response.error, `pact_active: ${response.error || "ok"}`);
        assertEqual(Array.isArray(response.data), true, "активные пакты являются массивом");
    } finally {
        await finishUser(context);
    }
});

test("pacts: входящие заявки", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("pact_incoming", {});
        assertOk(!response.error, `pact_incoming: ${response.error || "ok"}`);
    } finally {
        await finishUser(context);
    }
});

test("pacts: исходящие заявки", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("pact_outgoing", {});
        assertOk(!response.error, `pact_outgoing: ${response.error || "ok"}`);
    } finally {
        await finishUser(context);
    }
});

test("pacts: поиск игроков по имени", async () => {
    const context = await createFullUser({ spawn: true });
    const peer = await createFullUser({ spawn: true });
    try {
        await expectWsError(context.connection, "pact_search", { name: 123 }, "pacts.name_invalid", "имя не строка");
        const found = await requestOk(context.connection, "pact_search", { name: peer.credentials.username }, "поиск игрока");
        const row = found.find((player) => player.id === peer.user.id);
        assertOk(row !== undefined, "игрок найден по имени");
        assertEqual(row.username, peer.credentials.username, "имя найденного игрока");
        assertOk(!found.some((player) => player.id === context.user.id), "сам отправитель исключён из поиска");
        assertEqual((await requestOk(context.connection, "pact_search", { name: "nobody_here_987654321" }, "поиск без результата")).length, 0, "нет совпадений");
    } finally {
        await finishUser(context);
        await finishUser(peer);
    }
});

test("pacts: валидация заявки на пакт", async () => {
    const context = await createRichUser(RICH);
    const peer = await createRichUser(RICH);
    try {
        const admin = await getAdmin();
        const connection = context.connection;
        await expectWsError(connection, "pact_create", { target_id: context.user.id, days: 1 }, "pacts.self", "пакт самому себе");
        await expectWsError(connection, "pact_create", { target_id: peer.user.id, days: 2 }, "pacts.days_invalid", "недопустимая длительность 2");
        await expectWsError(connection, "pact_create", { target_id: peer.user.id, days: 0 }, "pacts.days_invalid", "нулевая длительность");
        await expectWsError(connection, "pact_create", { target_id: peer.user.id, days: "3" }, "pacts.days_invalid", "длительность не число");
        await expectWsError(connection, "pact_create", { target_id: "abc", days: 1 }, "pacts.target_invalid", "получатель не число");
        await expectWsError(connection, "pact_create", { target_id: 99999999, days: 1 }, "pacts.target_not_found", "несуществующий получатель");
        await setUserState(admin, context.user.id, { energy: 0 });
        await expectWsError(connection, "pact_create", { target_id: peer.user.id, days: 1 }, "common.not_enough_energy", "нет энергии на заявку");
    } finally {
        await finishUser(context);
        await finishUser(peer);
    }
});

test("pacts: заявка принимается и пакт становится активным для обоих игроков", async () => {
    const sender = await createRichUser(RICH);
    const target = await createRichUser(RICH);
    const outsider = await createRichUser(RICH);
    try {
        const requestId = await requestOk(sender.connection, "pact_create", { target_id: target.user.id, days: 1 }, "создание заявки");
        assertEqual(typeof requestId, "number", "id заявки — число");
        assertEqual((await getState(sender.connection)).energy, 9, "заявка стоит 1 энергию отправителю");

        const push = await takeEvent(target.connection, "mail_new");
        assertEqual(push.data.message_kind, "pact", "тип письма — пакт");
        assertEqual(push.data.sender_id, sender.user.id, "отправитель уведомления");
        assertEqual(push.data.peer_name, sender.credentials.username, "имя отправителя в уведомлении");
        assertEqual(typeof push.data.conversation_id, "number", "уведомление содержит диалог");

        const outgoing = await requestOk(sender.connection, "pact_outgoing", {}, "исходящие заявки");
        assertEqual(outgoing.length, 1, "одна исходящая заявка");
        assertEqual(outgoing[0].id, requestId, "id исходящей заявки");
        assertEqual(outgoing[0].target_id, target.user.id, "получатель заявки");
        assertEqual(outgoing[0].username, target.credentials.username, "имя получателя");
        assertEqual(outgoing[0].days, 1, "длительность заявки");
        assertEqual(outgoing[0].status, "pending", "статус заявки");
        const incoming = await requestOk(target.connection, "pact_incoming", {}, "входящие заявки");
        assertEqual(incoming.length, 1, "одна входящая заявка");
        assertEqual(incoming[0].id, requestId, "id входящей заявки");
        assertEqual(incoming[0].sender_id, sender.user.id, "отправитель входящей заявки");
        assertEqual(incoming[0].username, sender.credentials.username, "имя отправителя");
        assertEqual(incoming[0].days, 1, "длительность входящей заявки");
        assertEqual((await requestOk(sender.connection, "pact_active", {}, "активные пакты")).length, 0, "до принятия пакта нет");

        await expectWsError(sender.connection, "pact_create", { target_id: target.user.id, days: 3 }, "pacts.request_exists", "повторная заявка");
        await expectWsError(target.connection, "pact_create", { target_id: sender.user.id, days: 3 }, "pacts.request_exists", "встречная заявка");
        await expectWsError(outsider.connection, "pact_accept", { pact_id: requestId }, "pacts.not_target", "принять может только получатель");
        await expectWsError(target.connection, "pact_accept", { pact_id: 0 }, "pacts.request_invalid", "id заявки 0");
        await expectWsError(target.connection, "pact_accept", { pact_id: 99999999 }, "pacts.request_not_found", "несуществующая заявка");
        const admin = await getAdmin();
        await setUserState(admin, target.user.id, { energy: 0 });
        await expectWsError(target.connection, "pact_accept", { pact_id: requestId }, "common.not_enough_energy", "нет энергии на принятие");
        await setUserState(admin, target.user.id, { energy: 10 });

        assertEqual(await requestOk(target.connection, "pact_accept", { pact_id: requestId }, "принятие заявки"), true, "заявка принята");
        assertEqual((await getState(target.connection)).energy, 9, "принятие стоит 1 энергию получателю");
        const now = Math.floor(Date.now() / 1000);
        for (const context of [sender, target]) {
            const active = await requestOk(context.connection, "pact_active", {}, "активные пакты");
            assertEqual(active.length, 1, "один активный пакт");
            assertEqual(active[0].id, requestId, "id активного пакта");
            const peer = context === sender ? target : sender;
            assertEqual(active[0].peer_id, peer.user.id, "собеседник по пакту");
            assertEqual(active[0].username, peer.credentials.username, "имя собеседника");
            assertEqual(active[0].days, 1, "длительность пакта");
            assertOk(Math.abs(active[0].accepted_at - now) <= 5, `время принятия: ${active[0].accepted_at}`);
            assertEqual(active[0].expires_at - active[0].accepted_at, 86400, "пакт на 1 день");
        }
        await expectWsError(target.connection, "pact_accept", { pact_id: requestId }, "pacts.already_accepted", "повторное принятие");
        await expectWsError(sender.connection, "pact_decline", { pact_id: requestId }, "pacts.not_target", "отклонить может только получатель");
        await expectWsError(target.connection, "pact_decline", { pact_id: requestId }, "pacts.already_accepted", "отклонение принятого пакта");
        await expectWsError(sender.connection, "pact_create", { target_id: target.user.id, days: 3 }, "pacts.pact_active", "заявка при активном пакте");
        assertEqual((await requestOk(sender.connection, "pact_outgoing", {}, "исходящие заявки")).length, 0, "исходящих заявок нет");
        assertEqual((await requestOk(target.connection, "pact_incoming", {}, "входящие заявки")).length, 0, "входящих заявок нет");
    } finally {
        await finishUser(sender);
        await finishUser(target);
        await finishUser(outsider);
    }
});

test("pacts: отклонение заявки возвращает энергию отправителю", async () => {
    const sender = await createRichUser(RICH);
    const target = await createRichUser(RICH);
    const outsider = await createRichUser(RICH);
    try {
        const requestId = await requestOk(sender.connection, "pact_create", { target_id: target.user.id, days: 3 }, "создание заявки");
        await expectWsError(outsider.connection, "pact_decline", { pact_id: requestId }, "pacts.not_target", "отклонить может только получатель");
        await expectWsError(target.connection, "pact_decline", { pact_id: 99999999 }, "pacts.request_not_found", "несуществующая заявка");
        assertEqual(await requestOk(target.connection, "pact_decline", { pact_id: requestId }, "отклонение заявки"), true, "заявка отклонена");
        assertEqual((await getState(sender.connection)).energy, 10, "энергия возвращена отправителю");
        await expectWsError(target.connection, "pact_decline", { pact_id: requestId }, "pacts.request_declined", "повторное отклонение");
        await expectWsError(target.connection, "pact_accept", { pact_id: requestId }, "pacts.request_declined", "принятие отклонённой заявки");
        const outgoing = await requestOk(sender.connection, "pact_outgoing", {}, "исходящие заявки");
        assertEqual(outgoing.length, 1, "отклонённая заявка видна отправителю");
        assertEqual(outgoing[0].status, "declined", "статус отклонённой заявки");
        assertEqual((await requestOk(target.connection, "pact_incoming", {}, "входящие заявки")).length, 0, "у получателя нет входящих заявок");
        assertEqual((await requestOk(sender.connection, "pact_active", {}, "активные пакты")).length, 0, "активных пактов нет");
        await expectWsError(sender.connection, "pact_create", { target_id: target.user.id, days: 7 }, "pacts.request_exists", "заявка после отклонения");
    } finally {
        await finishUser(sender);
        await finishUser(target);
        await finishUser(outsider);
    }
});

test("pacts: возврат энергии при отклонении не превышает максимум 72", async () => {
    const sender = await createRichUser({ ...RICH, energy: 72 });
    const target = await createRichUser(RICH);
    try {
        const requestId = await requestOk(sender.connection, "pact_create", { target_id: target.user.id, days: 1 }, "создание заявки");
        assertEqual((await getState(sender.connection)).energy, 71, "энергия списана");
        assertEqual(await requestOk(target.connection, "pact_decline", { pact_id: requestId }, "отклонение заявки"), true, "заявка отклонена");
        assertEqual((await getState(sender.connection)).energy, 72, "возврат ограничен максимумом энергии");
    } finally {
        await finishUser(sender);
        await finishUser(target);
    }
});