// tests/scenarios/mail.test.js
import { test, after } from "node:test";
import {
    createFullUser, finishUser, createRichUser, getAdmin, adminSql, setUserState, getState,
    requestOk, expectWsError, takeEvent, closeAdmin
} from "../lib/fixtures.js";
import { assertOk, assertWsError, assertEqual } from "../lib/assert.js";

after(async () => {
    await closeAdmin();
});

const RICH = { money: 1000, limit_money: 5000, energy: 10 };

const liftCooldown = (admin, userId) =>
    adminSql(admin, `UPDATE messages SET created_at = created_at - 60 WHERE sender_id = ${Number(userId)} AND kind = 'message';`, "liftCooldown");

test("mail: пустой список входящих", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("mail_list", { page: 1, limit: 20 });
        assertOk(!response.error, `mail_list: ${response.error || "ok"}`);
        assertOk(Array.isArray(response.data) || (response.data && typeof response.data === "object"), "список писем является списком");
    } finally {
        await finishUser(context);
    }
});

test("mail: некорректная страница списка", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("mail_list", { page: 0 });
        assertWsError(response, "mail.page_invalid", "некорректная страница");
    } finally {
        await finishUser(context);
    }
});

test("mail: некорректный лимит списка", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("mail_list", { limit: 500 });
        assertWsError(response, "mail.limit_invalid", "некорректный лимит");
    } finally {
        await finishUser(context);
    }
});

test("mail: отправка без получателя", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("mail_send", { body: "текст письма" });
        assertWsError(response, "mail.recipient_invalid", "нет получателя");
    } finally {
        await finishUser(context);
    }
});

test("mail: отправка без тела письма", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("mail_send", { recipient: "someone" });
        assertWsError(response, "mail.body_invalid", "нет тела письма");
    } finally {
        await finishUser(context);
    }
});

test("mail: цена письма несуществующему получателю", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("mail_price", { recipient: "nobody_here_12345" });
        assertWsError(response, "mail.recipient_not_found", "несуществующий получатель");
    } finally {
        await finishUser(context);
    }
});

test("mail: цена письма себе", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("mail_price", { recipient: context.user.id });
        assertWsError(response, "mail.self_send", "письмо себе");
    } finally {
        await finishUser(context);
    }
});

test("mail: цена письма другому игроку", async () => {
    const sender = await createFullUser({ spawn: true });
    const peer = await createFullUser({ spawn: true });
    try {
        const response = await sender.connection.request("mail_price", { recipient: peer.user.id });
        assertOk(!response.error, `mail_price: ${response.error || "ok"}`);
        assertEqual(typeof response.data, "number", "цена письма является числом");
        assertOk(response.data > 0, `цена письма положительная, факт: ${response.data}`);
    } finally {
        await finishUser(sender);
        await finishUser(peer);
    }
});

test("mail: отправка письма, уведомление и прочтение", async () => {
    const sender = await createRichUser(RICH);
    const peer = await createFullUser({ spawn: true });
    try {
        const byName = await requestOk(sender.connection, "mail_price", { recipient: peer.credentials.username }, "цена по имени");
        const byId = await requestOk(sender.connection, "mail_price", { recipient: peer.user.id }, "цена по id");
        assertEqual(byName, byId, "цена по имени и по id совпадает");
        assertOk(byId >= 1, `цена не меньше минимальной: ${byId}`);
        const sent = await requestOk(sender.connection, "mail_send", { recipient: peer.user.id, body: "hello peer" }, "отправка письма");
        assertEqual(sent.peer_id, peer.user.id, "id получателя");
        assertEqual(typeof sent.conversation_id, "number", "id диалога");
        assertEqual(typeof sent.message_id, "number", "id письма");
        assertEqual(typeof sent.created_at, "number", "время отправки");
        const senderState = await getState(sender.connection);
        assertEqual(senderState.money, 1000 - byId, "стоимость письма списана");
        assertEqual(senderState.energy, 10, "письмо не тратит энергию");

        const push = await takeEvent(peer.connection, "mail_new");
        assertEqual(push.data.conversation_id, sent.conversation_id, "уведомление содержит диалог");
        assertEqual(push.data.kind, "direct", "тип диалога");
        assertEqual(push.data.message_kind, "message", "тип письма");
        assertEqual(push.data.body, "hello peer", "текст письма в уведомлении");
        assertEqual(push.data.sender_id, sender.user.id, "отправитель в уведомлении");
        assertEqual(push.data.from_name, sender.credentials.username, "имя отправителя в уведомлении");
        assertEqual(push.data.id, sent.message_id, "id письма в уведомлении");

        const unread = await requestOk(peer.connection, "mail_list", { page: 1, limit: 20 }, "список писем получателя");
        assertEqual(unread.unread_total, 1, "одно непрочитанное письмо");
        assertEqual(unread.chats.length, 1, "один диалог");
        const chat = unread.chats[0];
        assertEqual(chat.conversation_id, sent.conversation_id, "id диалога в списке");
        assertEqual(chat.kind, "direct", "тип диалога в списке");
        assertEqual(chat.peer_id, sender.user.id, "собеседник в списке");
        assertEqual(chat.peer_name, sender.credentials.username, "имя собеседника в списке");
        assertEqual(chat.last_kind, "message", "тип последнего письма");
        assertEqual(chat.last_body, "hello peer", "текст последнего письма");
        assertEqual(chat.unread, 1, "непрочитанных писем");
        assertEqual(typeof chat.last_at, "number", "время последнего письма");

        assertEqual(await requestOk(peer.connection, "mail_read", { conversation_id: sent.conversation_id }, "прочтение"), sent.conversation_id, "в ответе id диалога");
        const read = await requestOk(peer.connection, "mail_list", {}, "список после прочтения");
        assertEqual(read.unread_total, 0, "непрочитанных нет");
        assertEqual(read.chats[0].unread, 0, "диалог прочитан");

        const history = await requestOk(peer.connection, "mail_history", { conversation_id: sent.conversation_id }, "история диалога");
        assertEqual(history.peer_id, sender.user.id, "собеседник в истории");
        assertEqual(history.pages, 1, "одна страница истории");
        assertEqual(history.page, 1, "номер страницы истории");
        assertEqual(history.clan_member, false, "диалог не клановый");
        assertEqual(history.messages.length, 1, "одно письмо в истории");
        assertEqual(history.messages[0].id, sent.message_id, "id письма в истории");
        assertEqual(history.messages[0].sender_id, sender.user.id, "отправитель в истории");
        assertEqual(history.messages[0].from_name, sender.credentials.username, "имя отправителя в истории");
        assertEqual(history.messages[0].kind, "message", "тип письма в истории");
        assertEqual(history.messages[0].body, "hello peer", "текст письма в истории");

        const own = await requestOk(sender.connection, "mail_list", {}, "список писем отправителя");
        assertEqual(own.unread_total, 0, "у отправителя нет непрочитанных");
        assertEqual(own.chats[0].conversation_id, sent.conversation_id, "диалог виден отправителю");
        assertEqual(own.chats[0].unread, 0, "свой диалог без непрочитанных");
        assertEqual(own.chats[0].last_body, "hello peer", "текст последнего письма у отправителя");
    } finally {
        await finishUser(sender);
        await finishUser(peer);
    }
});

test("mail: кулдаун отправки и пагинация истории", async () => {
    const sender = await createRichUser(RICH);
    const peer = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        const connection = sender.connection;
        const recipient = { recipient: peer.user.id };
        const first = await requestOk(connection, "mail_send", { ...recipient, body: "one" }, "первое письмо");
        await expectWsError(connection, "mail_send", { ...recipient, body: "two" }, "mail.cooldown", "кулдаун отправки");
        await liftCooldown(admin, sender.user.id);
        const second = await requestOk(connection, "mail_send", { ...recipient, body: "two" }, "второе письмо");
        assertEqual(second.conversation_id, first.conversation_id, "письма в одном диалоге");
        await liftCooldown(admin, sender.user.id);
        const third = await requestOk(connection, "mail_send", { ...recipient, body: "three" }, "третье письмо");

        const history = await requestOk(connection, "mail_history", { conversation_id: first.conversation_id }, "история диалога");
        assertEqual(history.messages.length, 3, "три письма в истории");
        assertEqual(history.pages, 1, "одна страница по умолчанию");
        assertEqual(history.messages.map((message) => message.id).join(","), [third.message_id, second.message_id, first.message_id].join(","), "письма от новых к старым");
        const pageOne = await requestOk(connection, "mail_history", { conversation_id: first.conversation_id, limit: 2 }, "первая страница");
        assertEqual(pageOne.pages, 2, "две страницы при лимите 2");
        assertEqual(pageOne.page, 1, "номер первой страницы");
        assertEqual(pageOne.messages.length, 2, "два письма на первой странице");
        const pageTwo = await requestOk(connection, "mail_history", { conversation_id: first.conversation_id, page: 2, limit: 2 }, "вторая страница");
        assertEqual(pageTwo.messages.length, 1, "одно письмо на второй странице");
        assertEqual(pageTwo.messages[0].id, first.message_id, "на второй странице старейшее письмо");
        const beyond = await requestOk(connection, "mail_history", { conversation_id: first.conversation_id, page: 99, limit: 2 }, "страница за пределами");
        assertEqual(beyond.page, 2, "страница за пределами заменяется последней");

        await expectWsError(connection, "mail_history", { conversation_id: first.conversation_id, page: 0 }, "mail.page_invalid", "страница 0");
        await expectWsError(connection, "mail_history", { conversation_id: first.conversation_id, limit: 101 }, "mail.limit_invalid", "лимит 101");
        await expectWsError(connection, "mail_history", { conversation_id: "abc" }, "mail.conversation_invalid", "id диалога не число");
        await expectWsError(connection, "mail_history", { conversation_id: 99999999 }, "mail.conversation_invalid", "несуществующий диалог");
    } finally {
        await finishUser(sender);
        await finishUser(peer);
    }
});

test("mail: ошибки при отправке", async () => {
    const sender = await createRichUser(RICH);
    const peer = await createFullUser({ spawn: true });
    const outsider = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        const connection = sender.connection;
        const body = { body: "hi" };
        await expectWsError(connection, "mail_send", { recipient: peer.user.id, body: "x".repeat(1001) }, "mail.body_invalid", "письмо длиннее 1000 символов");
        await expectWsError(connection, "mail_send", { ...body, recipient: 99999999 }, "mail.recipient_not_found", "несуществующий id получателя");
        await expectWsError(connection, "mail_send", { ...body, recipient: "nobody_xyz_98765" }, "mail.recipient_not_found", "несуществующее имя получателя");
        await expectWsError(connection, "mail_send", { ...body, recipient: sender.user.id }, "mail.self_send", "письмо себе по id");
        await expectWsError(connection, "mail_send", { ...body, recipient: sender.credentials.username }, "mail.self_send", "письмо себе по имени");
        await expectWsError(connection, "mail_send", { ...body, recipient: true }, "mail.recipient_invalid", "получатель не число и не строка");
        await expectWsError(connection, "mail_send", { ...body, recipient: "" }, "mail.recipient_invalid", "пустой получатель");

        await setUserState(admin, sender.user.id, { money: 0 });
        await expectWsError(connection, "mail_send", { ...body, recipient: peer.user.id }, "mail.send_failed", "отправка без монет");
        await setUserState(admin, sender.user.id, { money: 1000 });
        const capital = await getState(connection);
        await setUserState(admin, sender.user.id, { capital_X: null, capital_Y: null });
        await expectWsError(connection, "mail_price", { recipient: peer.user.id }, "mail.capital_required", "нет столицы у отправителя");
        await expectWsError(connection, "mail_send", { ...body, recipient: peer.user.id }, "mail.capital_required", "отправка без столицы");
        await setUserState(admin, sender.user.id, { capital_X: capital.capital_X, capital_Y: capital.capital_Y });
        await setUserState(admin, peer.user.id, { capital_X: null, capital_Y: null });
        await expectWsError(connection, "mail_price", { recipient: peer.user.id }, "mail.capital_required", "нет столицы у получателя");
        await setUserState(admin, peer.user.id, { capital_X: capital.capital_X + 1, capital_Y: capital.capital_Y });

        const sent = await requestOk(connection, "mail_send", { ...body, recipient: peer.credentials.username.toUpperCase() }, "отправка по имени без учёта регистра");
        assertEqual(sent.peer_id, peer.user.id, "получатель найден по имени без учёта регистра");
        await expectWsError(outsider.connection, "mail_history", { conversation_id: sent.conversation_id }, "mail.conversation_invalid", "история чужого диалога");
        await expectWsError(outsider.connection, "mail_read", { conversation_id: sent.conversation_id }, "mail.conversation_invalid", "прочтение чужого диалога");
        await expectWsError(outsider.connection, "mail_read", { conversation_id: "abc" }, "mail.conversation_invalid", "id диалога не число");
    } finally {
        await finishUser(sender);
        await finishUser(peer);
        await finishUser(outsider);
    }
});

test("mail: поиск получателей", async () => {
    const context = await createFullUser({ spawn: true });
    const peer = await createFullUser({ spawn: true });
    try {
        await expectWsError(context.connection, "mail_search", { name: 123 }, "mail.recipient_invalid", "имя не строка");
        await expectWsError(context.connection, "mail_search", { name: "  " }, "mail.recipient_invalid", "пустое имя");
        const found = await requestOk(context.connection, "mail_search", { name: peer.credentials.username }, "поиск получателя");
        const row = found.find((user) => user.id === peer.user.id);
        assertOk(row !== undefined, "получатель найден по имени");
        assertEqual(row.username, peer.credentials.username, "имя найденного получателя");
        assertOk(!found.some((user) => user.id === context.user.id), "сам отправитель исключён из поиска");
    } finally {
        await finishUser(context);
        await finishUser(peer);
    }
});

test("mail: редактирование своего письма", async () => {
    const sender = await createRichUser(RICH);
    const peer = await createFullUser({ spawn: true });
    try {
        const connection = sender.connection;
        const sent = await requestOk(connection, "mail_send", { recipient: peer.user.id, body: "first version" }, "отправка письма");
        await expectWsError(peer.connection, "mail_edit", { message_id: sent.message_id, body: "hacked" }, "mail.message_invalid", "чужое письмо");
        await expectWsError(connection, "mail_edit", { message_id: 99999999, body: "text" }, "mail.message_invalid", "несуществующее письмо");
        await expectWsError(connection, "mail_edit", { message_id: "abc", body: "text" }, "mail.message_invalid", "id письма не число");
        await expectWsError(connection, "mail_edit", { message_id: sent.message_id, body: "" }, "mail.body_invalid", "пустой текст");
        await expectWsError(connection, "mail_edit", { message_id: sent.message_id, body: "x".repeat(1001) }, "mail.body_invalid", "текст длиннее 1000 символов");
        await requestOk(connection, "mail_edit", { message_id: sent.message_id, body: "edited version" }, "редактирование");

        const push = await takeEvent(peer.connection, "mail_edited");
        assertEqual(push.data.conversation_id, sent.conversation_id, "уведомление содержит диалог");
        assertEqual(push.data.message_id, sent.message_id, "уведомление содержит письмо");
        assertEqual(push.data.body, "edited version", "уведомление содержит новый текст");
        const history = await requestOk(peer.connection, "mail_history", { conversation_id: sent.conversation_id }, "история после редактирования");
        assertEqual(history.messages[0].body, "edited version", "новый текст письма");
        assertOk(String(history.messages[0].data).includes("edited"), `письмо помечено как отредактированное: ${history.messages[0].data}`);

        const requestId = await requestOk(connection, "pact_create", { target_id: peer.user.id, days: 1 }, "создание заявки на пакт");
        assertEqual(typeof requestId, "number", "заявка на пакт создана");
        await takeEvent(peer.connection, "mail_new");
        const withPact = await requestOk(peer.connection, "mail_history", { conversation_id: sent.conversation_id }, "история с уведомлением пакта");
        const pactMessage = withPact.messages.find((message) => message.kind === "pact");
        assertOk(pactMessage !== undefined, "уведомление о пакте попало в тот же диалог");
        await expectWsError(connection, "mail_edit", { message_id: pactMessage.id, body: "text" }, "mail.message_invalid", "служебное письмо нельзя редактировать");
    } finally {
        await finishUser(sender);
        await finishUser(peer);
    }
});

test("mail: удаление диалога", async () => {
    const sender = await createRichUser(RICH);
    const peer = await createFullUser({ spawn: true });
    const outsider = await createFullUser({ spawn: true });
    try {
        const sent = await requestOk(sender.connection, "mail_send", { recipient: peer.user.id, body: "to be deleted" }, "отправка письма");
        await expectWsError(outsider.connection, "mail_delete", { conversation_id: sent.conversation_id }, "mail.conversation_invalid", "удаление чужого диалога");
        await expectWsError(peer.connection, "mail_delete", { conversation_id: "abc" }, "mail.conversation_invalid", "id диалога не число");
        await expectWsError(peer.connection, "mail_delete", { conversation_id: 99999999 }, "mail.conversation_invalid", "несуществующий диалог");
        await requestOk(peer.connection, "mail_delete", { conversation_id: sent.conversation_id }, "удаление диалога");

        const push = await takeEvent(sender.connection, "mail_deleted");
        assertEqual(push.data.conversation_id, sent.conversation_id, "уведомление содержит диалог");
        for (const context of [sender, peer]) {
            const list = await requestOk(context.connection, "mail_list", {}, "список после удаления");
            assertOk(!list.chats.some((chat) => chat.conversation_id === sent.conversation_id), "диалог исчез из списка");
            await expectWsError(context.connection, "mail_history", { conversation_id: sent.conversation_id }, "mail.conversation_invalid", "история удалённого диалога");
        }
        await expectWsError(peer.connection, "mail_read", { conversation_id: sent.conversation_id }, "mail.conversation_invalid", "прочтение удалённого диалога");
    } finally {
        await finishUser(sender);
        await finishUser(peer);
        await finishUser(outsider);
    }
});