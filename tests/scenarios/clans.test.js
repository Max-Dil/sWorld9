// tests/scenarios/clans.test.js
import { test, after } from "node:test";
import {
    createFullUser, finishUser, createRichUser, getAdmin, adminQuery, setUserState, getState,
    requestOk, expectWsError, uniqueName, closeAdmin
} from "../lib/fixtures.js";
import { assertOk, assertWsError, assertEqual } from "../lib/assert.js";

after(async () => {
    await closeAdmin();
});

const RICH = { money: 5000, limit_money: 10000, gold: 2000, limit_resources: 5000, energy: 20 };

test("clans: некорректное имя при создании", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("clans_create", { name: 12345 });
        assertWsError(response, "clans.name_invalid", "некорректное имя клана");
    } finally {
        await finishUser(context);
    }
});

test("clans: создание клана без ресурсов отклоняется", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("clans_create", { name: "TestClan" });
        assertWsError(response, "common.not_enough_resources", "создание клана требует 1000 золота");
    } finally {
        await finishUser(context);
    }
});

test("clans: список кланов", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("clans_list", {});
        assertOk(!response.error, `clans_list: ${response.error || "ok"}`);
        assertEqual(Array.isArray(response.data), true, "список кланов является массивом");
    } finally {
        await finishUser(context);
    }
});

test("clans: поиск кланов с некорректным запросом", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const response = await context.connection.request("clans_list", { query: 123 });
        assertWsError(response, "clans.query_invalid", "некорректный запрос поиска");
    } finally {
        await finishUser(context);
    }
});

test("clans: информация о клане у игрока без клана", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const info = await requestOk(context.connection, "clans_info", {}, "информация без клана");
        assertOk(info.clan === undefined || info.clan === null, "клан отсутствует");
        assertEqual(info.members.length, 0, "список участников пуст");
        assertEqual(info.deposits.length, 0, "список вкладов пуст");
    } finally {
        await finishUser(context);
    }
});

test("clans: создание клана списывает 1000 золота и 1 энергию", async () => {
    const leader = await createRichUser(RICH);
    const other = await createRichUser(RICH);
    try {
        const clanName = uniqueName("Clan");
        const connection = leader.connection;
        await expectWsError(connection, "clans_create", { name: "a" }, "clans.name_invalid", "имя короче 2 символов");
        await expectWsError(connection, "clans_create", { name: "x".repeat(33) }, "clans.name_invalid", "имя длиннее 32 символов");
        const clanId = await requestOk(connection, "clans_create", { name: `  ${clanName}  ` }, "создание клана");
        assertEqual(typeof clanId, "number", "id клана — число");
        const state = await getState(connection);
        assertEqual(state.gold, 1000, "списано 1000 золота");
        assertEqual(state.energy, 19, "списана 1 энергия");
        assertEqual(state.clan_id, clanId, "clan_id в данных игрока");

        const info = await requestOk(connection, "clans_info", {}, "информация о клане");
        assertEqual(info.clan.id, clanId, "id клана");
        assertEqual(info.clan.name, clanName, "имя клана обрезано по краям");
        assertEqual(info.clan.my_role, "leader", "создатель — глава");
        assertEqual(info.clan.bank, 0, "казна пуста");
        assertEqual(info.clan.private, false, "новый клан публичный");
        assertEqual(info.clan.bonus.percent, 0, "бонус казны до первого порога");
        assertEqual(info.clan.bonus.next_threshold, 100000, "порог первого бонуса");
        assertEqual(typeof info.clan.chat_conversation_id, "number", "id чата клана");
        assertEqual(info.members.length, 1, "в клане один участник");
        assertEqual(info.members[0].user_id, leader.user.id, "участник — создатель");
        assertEqual(info.members[0].username, leader.credentials.username, "имя участника");
        assertEqual(info.members[0].role, "leader", "роль создателя");
        assertEqual(info.members[0].contribution, 0, "вклад создателя");
        assertOk(Array.isArray(info.quests) && info.quests.length > 0, "квесты клана выданы");
        assertEqual(info.deposits.length, 0, "вкладов нет");
        assertEqual(typeof info.next_maintenance_at, "number", "время обслуживания клана");

        await expectWsError(connection, "clans_create", { name: `${clanName}2` }, "clans.already_in_clan", "повторное создание клана");
        await expectWsError(other.connection, "clans_create", { name: clanName }, "clans.name_taken", "занятое имя клана");

        const list = await requestOk(connection, "clans_list", { query: clanName }, "поиск клана");
        const row = list.find((clan) => clan.id === clanId);
        assertOk(row !== undefined, "клан найден в списке");
        assertEqual(row.members, 1, "число участников в списке");
        assertEqual(row.leader_name, leader.credentials.username, "имя главы в списке");
        assertEqual(row.bonus, 0, "бонус в списке");
    } finally {
        await finishUser(leader);
        await finishUser(other);
    }
});

test("clans: вступление в публичный клан и выход из него", async () => {
    const leader = await createRichUser(RICH);
    const member = await createFullUser({ spawn: true });
    try {
        const clanId = await requestOk(leader.connection, "clans_create", { name: uniqueName("Clan") }, "создание клана");
        const connection = member.connection;
        await expectWsError(connection, "clans_join", { clan_id: 0 }, "clans.clan_invalid", "id клана 0");
        await expectWsError(connection, "clans_join", { clan_id: "abc" }, "clans.clan_invalid", "id клана не число");
        await expectWsError(connection, "clans_join", { clan_id: 99999999 }, "clans.not_found", "несуществующий клан");
        assertEqual(await requestOk(connection, "clans_join", { clan_id: clanId }, "вступление"), clanId, "в ответе id клана");
        const info = await requestOk(connection, "clans_info", {}, "информация после вступления");
        assertEqual(info.clan.id, clanId, "id клана");
        assertEqual(info.clan.my_role, "member", "вступивший — участник");
        assertEqual(info.members.length, 2, "в клане два участника");
        await expectWsError(connection, "clans_join", { clan_id: clanId }, "clans.already_in_clan", "повторное вступление");
        await expectWsError(leader.connection, "clans_leave", {}, "clans.leader_leave", "глава не может выйти");

        assertEqual(await requestOk(connection, "clans_leave", {}, "выход"), clanId, "в ответе id клана");
        const left = await requestOk(connection, "clans_info", {}, "информация после выхода");
        assertOk(left.clan === undefined || left.clan === null, "клена нет после выхода");
        assertEqual(left.members.length, 0, "список участников пуст после выхода");
        await expectWsError(connection, "clans_leave", {}, "clans.not_in_clan", "повторный выход");

        assertEqual(await requestOk(connection, "clans_join", { clan_id: clanId }, "повторное вступление"), clanId, "в ответе id клана");
        const rejoined = await requestOk(connection, "clans_info", {}, "информация после повторного вступления");
        assertEqual(rejoined.clan.my_role, "member", "роль после повторного вступления");
        const list = await requestOk(connection, "clans_list", {}, "список кланов");
        const row = list.find((clan) => clan.id === clanId);
        assertOk(row !== undefined, "клан в общем списке");
        assertEqual(row.members, 2, "число участников в списке");
    } finally {
        await finishUser(leader);
        await finishUser(member);
    }
});

test("clans: приватный клан пускает только по приглашению", async () => {
    const leader = await createRichUser(RICH);
    const otherLeader = await createRichUser(RICH);
    const member = await createFullUser({ spawn: true });
    const guest = await createFullUser({ spawn: true });
    try {
        const otherName = uniqueName("Clan");
        const clanId = await requestOk(leader.connection, "clans_create", { name: uniqueName("Clan") }, "создание клана");
        await requestOk(otherLeader.connection, "clans_create", { name: otherName }, "создание второго клана");
        await requestOk(member.connection, "clans_join", { clan_id: clanId }, "вступление в публичный клан");
        const lead = leader.connection;
        assertEqual(await requestOk(lead, "clans_settings", { private: true }, "закрытие клана"), true, "настройка применена");
        const closed = await requestOk(lead, "clans_info", {}, "информация о закрытом клане");
        assertEqual(closed.clan.private, true, "клан стал приватным");

        await expectWsError(guest.connection, "clans_join", { clan_id: clanId }, "clans.private_clan", "вход в приватный клан");
        const list = await requestOk(guest.connection, "clans_list", {}, "список кланов");
        assertOk(!list.some((clan) => clan.id === clanId), "приватный клан скрыт из списка");

        await expectWsError(guest.connection, "clans_invite_create", {}, "clans.not_in_clan", "ссылка вне клана");
        await expectWsError(lead, "clans_settings", {}, "clans.settings_empty", "пустые настройки");
        await expectWsError(lead, "clans_settings", { name: 123 }, "clans.name_invalid", "имя не строка");
        await expectWsError(lead, "clans_settings", { private: "yes" }, "clans.private_invalid", "флаг не булев");
        await expectWsError(member.connection, "clans_settings", { private: false }, "clans.no_permission", "настройки меняет только глава");
        await expectWsError(lead, "clans_settings", { name: otherName }, "clans.name_taken", "занятое имя");
        const newName = uniqueName("Clan");
        assertEqual(await requestOk(lead, "clans_settings", { name: newName }, "переименование"), true, "переименование применено");
        const renamed = await requestOk(lead, "clans_info", {}, "информация после переименования");
        assertEqual(renamed.clan.name, newName, "новое имя клана");
        await expectWsError(lead, "clans_settings", { name: "x" }, "clans.name_invalid", "слишком короткое имя");

        await expectWsError(guest.connection, "clans_invite_join", { token: 123 }, "clans.invite_invalid", "токен не строка");
        await expectWsError(guest.connection, "clans_invite_join", { token: "bad-token" }, "clans.invite_invalid", "несуществующий токен");
        const invite = await requestOk(lead, "clans_invite_create", {}, "создание ссылки");
        assertEqual(typeof invite.token, "string", "токен ссылки");
        assertOk(invite.expires_at > Math.floor(Date.now() / 1000), "срок действия ссылки в будущем");
        const invites = await requestOk(lead, "clans_invite_list", {}, "список ссылок");
        assertEqual(invites.length, 1, "одна активная ссылка");
        assertEqual(invites[0].token, invite.token, "токен в списке ссылок");
        await expectWsError(member.connection, "clans_invite_create", {}, "clans.no_permission", "ссылку создаёт глава или заместитель");
        await expectWsError(member.connection, "clans_invite_list", {}, "clans.no_permission", "список ссылок видит глава или заместитель");

        assertEqual(await requestOk(guest.connection, "clans_invite_join", { token: invite.token }, "вход по ссылке"), newName, "в ответе имя клана");
        const joined = await requestOk(guest.connection, "clans_info", {}, "информация после входа по ссылке");
        assertEqual(joined.clan.my_role, "member", "вошедший по ссылке — участник");
        await expectWsError(guest.connection, "clans_invite_join", { token: invite.token }, "clans.invite_invalid", "ссылка одноразовая");
        assertEqual((await requestOk(lead, "clans_invite_list", {}, "список ссылок")).length, 0, "ссылка удалена после использования");
    } finally {
        await finishUser(leader);
        await finishUser(otherLeader);
        await finishUser(member);
        await finishUser(guest);
    }
});

test("clans: лимит активных пригласительных ссылок", async () => {
    const leader = await createRichUser(RICH);
    try {
        await requestOk(leader.connection, "clans_create", { name: uniqueName("Clan") }, "создание клана");
        for (let index = 0; index < 10; index += 1) {
            await requestOk(leader.connection, "clans_invite_create", {}, `ссылка ${index + 1}`);
        }
        await expectWsError(leader.connection, "clans_invite_create", {}, "clans.invite_limit", "одиннадцатая ссылка");
        assertEqual((await requestOk(leader.connection, "clans_invite_list", {}, "список ссылок")).length, 10, "десять активных ссылок");
    } finally {
        await finishUser(leader);
    }
});

test("clans: роли, кик, бан-лист, передача главы и роспуск", async () => {
    const leader = await createRichUser(RICH);
    const first = await createFullUser({ spawn: true });
    const second = await createFullUser({ spawn: true });
    const outsider = await createFullUser({ spawn: true });
    try {
        const clanId = await requestOk(leader.connection, "clans_create", { name: uniqueName("Clan") }, "создание клана");
        await requestOk(first.connection, "clans_join", { clan_id: clanId }, "вступление первого");
        await requestOk(second.connection, "clans_join", { clan_id: clanId }, "вступление второго");
        const lead = leader.connection;
        const roleOf = async (context, label) => {
            const info = await requestOk(context.connection, "clans_info", {}, label);
            return info.clan && info.clan.my_role;
        };

        await expectWsError(lead, "clans_promote", { user_id: 0 }, "clans.target_invalid", "id цели 0");
        await expectWsError(lead, "clans_promote", { user_id: 99999999 }, "clans.target_not_found", "цель вне клана");
        assertEqual(await requestOk(lead, "clans_promote", { user_id: first.user.id }, "повышение"), true, "повышение выполнено");
        assertEqual(await roleOf(first, "роль первого"), "deputy", "первый — заместитель");
        await expectWsError(lead, "clans_promote", { user_id: first.user.id }, "clans.target_role_invalid", "повторное повышение");
        await expectWsError(first.connection, "clans_promote", { user_id: second.user.id }, "clans.no_permission", "повышает только глава");
        await expectWsError(lead, "clans_demote", { user_id: second.user.id }, "clans.target_role_invalid", "понижение обычного участника");
        assertEqual(await requestOk(lead, "clans_demote", { user_id: first.user.id }, "понижение"), true, "понижение выполнено");
        assertEqual(await roleOf(first, "роль первого"), "member", "первый снова участник");

        await expectWsError(second.connection, "clans_kick", { user_id: first.user.id }, "clans.no_permission", "участник не кикает");
        await expectWsError(lead, "clans_kick", { user_id: leader.user.id }, "clans.target_invalid", "нельзя кикнуть самого себя");
        await expectWsError(lead, "clans_kick", { user_id: 99999999 }, "clans.target_not_found", "цель кика вне клана");
        assertEqual(await requestOk(lead, "clans_kick", { user_id: second.user.id }, "кик"), true, "кик выполнен");
        assertEqual(await roleOf(second, "роль второго"), undefined, "выгнанный не в клане");
        await expectWsError(second.connection, "clans_join", { clan_id: clanId }, "clans.banned", "вход после кика");
        const bans = await requestOk(lead, "clans_bans", {}, "бан-лист");
        assertEqual(bans.length, 1, "одна запись в бан-листе");
        assertEqual(bans[0].user_id, second.user.id, "забаненный");
        assertEqual(bans[0].username, second.credentials.username, "имя забаненного");
        assertEqual(bans[0].kicker_name, leader.credentials.username, "имя кикнувшего");
        assertEqual(typeof bans[0].banned_at, "number", "время бана");
        await expectWsError(first.connection, "clans_bans", {}, "clans.no_permission", "бан-лист видит только глава");
        await expectWsError(lead, "clans_unban", { user_id: 99999999 }, "clans.ban_not_found", "бана нет");
        assertEqual(await requestOk(lead, "clans_unban", { user_id: second.user.id }, "разбан"), true, "разбан выполнен");
        assertEqual((await requestOk(lead, "clans_bans", {}, "бан-лист")).length, 0, "бан-лист пуст");
        assertEqual(await requestOk(second.connection, "clans_join", { clan_id: clanId }, "вход после разбана"), clanId, "вход после разбана");

        await expectWsError(first.connection, "clans_transfer", { user_id: second.user.id }, "clans.no_permission", "передаёт только глава");
        await expectWsError(lead, "clans_transfer", { user_id: leader.user.id }, "clans.target_invalid", "нельзя передать главу самому себе");
        await expectWsError(lead, "clans_transfer", { user_id: outsider.user.id }, "clans.target_not_found", "цель передачи вне клана");
        assertEqual(await requestOk(lead, "clans_transfer", { user_id: first.user.id }, "передача главы"), true, "передача выполнена");
        assertEqual(await roleOf(leader, "роль бывшего главы"), "member", "бывший глава — участник");
        assertEqual(await roleOf(first, "роль нового главы"), "leader", "новый глава");

        await expectWsError(leader.connection, "clans_dissolve", {}, "clans.no_permission", "распускает только глава");
        await expectWsError(outsider.connection, "clans_dissolve", {}, "clans.not_in_clan", "роспуск вне клана");
        assertEqual(await requestOk(first.connection, "clans_dissolve", {}, "роспуск"), clanId, "в ответе id клана");
        assertEqual(await roleOf(first, "роль после роспуска"), undefined, "глава без клана");
        assertEqual(await roleOf(second, "роль после роспуска"), undefined, "участник без клана");
        const admin = await getAdmin();
        const rows = await adminQuery(admin, `SELECT COUNT(*) AS total FROM clans WHERE id = ${clanId};`);
        assertEqual(Number(rows[0].total), 0, "клан удалён из базы");
    } finally {
        await finishUser(leader);
        await finishUser(first);
        await finishUser(second);
        await finishUser(outsider);
    }
});

test("clans: вклад в казну и чат клана", async () => {
    const leader = await createRichUser(RICH);
    const member = await createFullUser({ spawn: true });
    const outsider = await createFullUser({ spawn: true });
    try {
        const clanId = await requestOk(leader.connection, "clans_create", { name: uniqueName("Clan") }, "создание клана");
        await requestOk(member.connection, "clans_join", { clan_id: clanId }, "вступление");
        const admin = await getAdmin();
        const connection = member.connection;
        await expectWsError(outsider.connection, "clans_deposit", { amount: 10 }, "clans.not_in_clan", "вклад вне клана");
        await expectWsError(connection, "clans_deposit", { amount: 0 }, "clans.amount_invalid", "вклад 0");
        await expectWsError(connection, "clans_deposit", { amount: -5 }, "clans.amount_invalid", "отрицательный вклад");
        await setUserState(admin, member.user.id, { money: 200, limit_money: 1000, energy: 10 });
        await expectWsError(connection, "clans_deposit", { amount: 500 }, "common.not_enough_resources", "вклад больше баланса");
        await setUserState(admin, member.user.id, { energy: 0 });
        await expectWsError(connection, "clans_deposit", { amount: 50 }, "common.not_enough_energy", "вклад без энергии");
        await setUserState(admin, member.user.id, { energy: 10 });
        assertEqual(await requestOk(connection, "clans_deposit", { amount: 50 }, "вклад"), true, "вклад внесён");
        const state = await getState(connection);
        assertEqual(state.money, 150, "вклад списан с баланса");
        assertEqual(state.energy, 9, "вклад стоит 1 энергию");
        const info = await requestOk(leader.connection, "clans_info", {}, "информация о клане");
        assertEqual(info.clan.bank, 50, "казна пополнена");
        const contributor = info.members.find((row) => row.user_id === member.user.id);
        assertEqual(contributor.contribution, 50, "вклад участника");
        assertEqual(contributor.percent, 100, "доля участника в казне");

        await expectWsError(outsider.connection, "clans_chat_send", { message: "hi" }, "clans.not_in_clan", "чат вне клана");
        await expectWsError(connection, "clans_chat_send", { message: "   " }, "clans.chat_message_invalid", "пустое сообщение");
        await expectWsError(connection, "clans_chat_send", { message: 123 }, "clans.chat_message_invalid", "сообщение не строка");
        await expectWsError(connection, "clans_chat_send", { message: "x".repeat(201) }, "clans.chat_message_invalid", "слишком длинное сообщение");
        const sent = await requestOk(connection, "clans_chat_send", { message: "hello clan" }, "сообщение в чат клана");
        assertEqual(sent.conversation_id, info.clan.chat_conversation_id, "id диалога чата клана");
        assertEqual(typeof sent.message_id, "number", "id сообщения");
        assertEqual(typeof sent.created_at, "number", "время сообщения");
        await expectWsError(connection, "clans_chat_send", { message: "hello again" }, "clans.chat_cooldown", "кулдаун чата клана");
    } finally {
        await finishUser(leader);
        await finishUser(member);
        await finishUser(outsider);
    }
});

test("clans: лимит участников клана", async () => {
    const leader = await createRichUser(RICH);
    const clanId = await requestOk(leader.connection, "clans_create", { name: uniqueName("Clan") }, "создание клана");
    try {
        for (let index = 0; index < 19; index += 1) {
            const member = await createFullUser({ spawn: true });
            try {
                assertEqual(await requestOk(member.connection, "clans_join", { clan_id: clanId }, `вступление ${index + 2}`), clanId, "в ответе id клана");
            } finally {
                await finishUser(member);
            }
        }
        const info = await requestOk(leader.connection, "clans_info", {}, "информация о полном клане");
        assertEqual(info.members.length, 20, "в клане 20 участников");
        const extra = await createFullUser({ spawn: true });
        try {
            await expectWsError(extra.connection, "clans_join", { clan_id: clanId }, "clans.limit_members", "двадцать первый участник");
        } finally {
            await finishUser(extra);
        }
    } finally {
        await finishUser(leader);
    }
});