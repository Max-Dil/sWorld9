// tests/scenarios/telegram.test.js
import { test, after } from "node:test";
import {
    createFullUser, finishUser, createRichUser, getAdmin, adminLua, adminSql, setUserState, setCellState,
    spawnCells, placeArmyNear, requestOk, uniqueName, readStubTelegram, findStubTelegram, waitStubTelegram,
    closeAdmin
} from "../lib/fixtures.js";
import { assertOk, assertEqual } from "../lib/assert.js";

after(async () => {
    await closeAdmin();
});

const ATTACKER = {
    money: 5000, limit_money: 20000, wood: 3000, stone: 3000, iron: 3000, gold: 3000, limit_resources: 10000,
    energy: 40, limit_military: 200, limit_squads: 10
};
const CLAN_RICH = { money: 5000, limit_money: 10000, gold: 2000, limit_resources: 5000, energy: 20 };
const INFANTRY = 0;

let chatSeq = 700000000;
const nextChatId = () => {
    chatSeq += 1;
    return chatSeq;
};

test("telegram: защитник получает уведомление об атаке", async () => {
    const attacker = await createRichUser(ATTACKER);
    const defender = await createFullUser({ spawn: true });
    const chatId = nextChatId();
    try {
        const admin = await getAdmin();
        await setUserState(admin, attacker.user.id, { protect_until: null });
        await setUserState(admin, defender.user.id, { protect_until: null, tg_chat_id: chatId });
        const defenderCells = await spawnCells(admin, defender.user.id);
        const [target] = defenderCells.free;
        const slot = await placeArmyNear(admin, attacker, target, INFANTRY, 10);
        await requestOk(attacker.connection, "grid_unit_attack", { x: slot.x, y: slot.y, tx: target.x, ty: target.y }, "атака на клетку");
        const message = await waitStubTelegram((item) => item.chat_id === chatId, 15000, "уведомление об атаке");
        assertOk(message.text.includes("Тебя атаковали"), `русский текст уведомления: ${message.text}`);
        assertOk(message.text.includes("You have been attacked"), `английский текст уведомления: ${message.text}`);
        assertOk(message.text.includes(`(${target.x}, ${target.y})`), `координаты клетки в уведомлении: ${message.text}`);
        assertOk(message.text.includes(attacker.credentials.username), `имя атакующего в уведомлении: ${message.text}`);
    } finally {
        await finishUser(attacker);
        await finishUser(defender);
    }
});

test("telegram: без chat_id уведомление об атаке не отправляется", async () => {
    const attacker = await createRichUser(ATTACKER);
    const defender = await createFullUser({ spawn: true });
    try {
        const admin = await getAdmin();
        await setUserState(admin, attacker.user.id, { protect_until: null });
        await setUserState(admin, defender.user.id, { protect_until: null });
        const defenderCells = await spawnCells(admin, defender.user.id);
        const [target] = defenderCells.free;
        const slot = await placeArmyNear(admin, attacker, target, INFANTRY, 10);
        const before = readStubTelegram().length;
        await requestOk(attacker.connection, "grid_unit_attack", { x: slot.x, y: slot.y, tx: target.x, ty: target.y }, "атака на клетку");
        await new Promise((resolve) => setTimeout(resolve, 1000));
        assertEqual(readStubTelegram().length, before, "в стаб telegram не пришло ни одного сообщения");
    } finally {
        await finishUser(attacker);
        await finishUser(defender);
    }
});

test("telegram: лорд получает уведомление о восстании вассала", async () => {
    const vassal = await createRichUser({ energy: 40 });
    const lord = await createFullUser({ spawn: true });
    const chatId = nextChatId();
    try {
        const admin = await getAdmin();
        await setUserState(admin, lord.user.id, { tg_chat_id: chatId, captured_territories: 1 });
        const { free } = await spawnCells(admin, vassal.user.id);
        const [cell] = free;
        await setCellState(admin, cell.x, cell.y, { invader_id: lord.user.id });
        await setUserState(admin, vassal.user.id, { energy: 72 });
        await requestOk(vassal.connection, "grid_cell_revolt", { x: cell.x, y: cell.y }, "восстание");
        const message = await waitStubTelegram((item) => item.chat_id === chatId, 15000, "уведомление о восстании");
        assertOk(message.text.includes("Твой вассал восстал"), `русский текст уведомления: ${message.text}`);
        assertOk(message.text.includes("Your vassal has revolted"), `английский текст уведомления: ${message.text}`);
        assertOk(message.text.includes(vassal.credentials.username), `имя вассала в уведомлении: ${message.text}`);
        assertOk(message.text.includes(`(${cell.x}, ${cell.y})`), `координаты клетки в уведомлении: ${message.text}`);
    } finally {
        await finishUser(vassal);
        await finishUser(lord);
    }
});

test("telegram: изгнанный из клана получает уведомление", async () => {
    const leader = await createRichUser(CLAN_RICH);
    const member = await createFullUser({ spawn: true });
    const chatId = nextChatId();
    const clanName = uniqueName("tg");
    try {
        const admin = await getAdmin();
        const clanId = await requestOk(leader.connection, "clans_create", { name: clanName }, "создание клана");
        await requestOk(member.connection, "clans_join", { clan_id: clanId }, "вступление в клан");
        await setUserState(admin, member.user.id, { tg_chat_id: chatId });
        await requestOk(leader.connection, "clans_kick", { user_id: member.user.id }, "изгнание из клана");
        const message = await waitStubTelegram((item) => item.chat_id === chatId, 15000, "уведомление об изгнании");
        assertOk(message.text.includes("Тебя изгнали из клана"), `русский текст уведомления: ${message.text}`);
        assertOk(message.text.includes("You have been expelled"), `английский текст уведомления: ${message.text}`);
        assertOk(message.text.includes(clanName), `название клана в уведомлении: ${message.text}`);
    } finally {
        await finishUser(leader);
        await finishUser(member);
    }
});

test("telegram: новый ход получают только онлайн-игроки с chat_id", async () => {
    const online = await createFullUser({ spawn: true });
    const offline = await createFullUser({ spawn: true });
    const onlineChat = nextChatId();
    const offlineChat = nextChatId();
    try {
        const admin = await getAdmin();
        await setUserState(admin, online.user.id, { tg_chat_id: onlineChat });
        await setUserState(admin, offline.user.id, { tg_chat_id: offlineChat });
        await finishUser(offline);
        await new Promise((resolve) => setTimeout(resolve, 500));
        await adminLua(admin, 'require("tasks.works.tick").run()', {}, "задача тика");
        const message = await waitStubTelegram((item) => item.chat_id === onlineChat, 20000, "уведомление о новом ходе");
        assertOk(message.text.includes("Новый ход"), `русский текст уведомления: ${message.text}`);
        assertOk(message.text.includes("A new turn"), `английский текст уведомления: ${message.text}`);
        await new Promise((resolve) => setTimeout(resolve, 500));
        assertEqual(findStubTelegram((item) => item.chat_id === offlineChat), null, "офлайн-игрок не получил уведомление");
    } finally {
        await finishUser(online);
        await finishUser(offline);
    }
});

test("telegram: боты не получают уведомления", async () => {
    const bot = await createFullUser({ spawn: true });
    const chatId = nextChatId();
    try {
        const admin = await getAdmin();
        await adminSql(admin, `UPDATE users SET tg_chat_id = ${chatId}, is_bot = 1 WHERE id = ${bot.user.id};`, "флаг бота");
        const before = readStubTelegram().length;
        const data = await adminLua(admin, `
local send_to_user = require("services.telegram.send_to_user")
local ok, err = send_to_user(${bot.user.id}, "тестовое сообщение")
print(tostring(ok) .. " " .. tostring(err))
`, {}, "отправка боту");
        assertEqual(data.output[0], "false nil", "бот пропущен без ошибки");
        await new Promise((resolve) => setTimeout(resolve, 500));
        assertEqual(readStubTelegram().length, before, "боту ничего не отправлено");
    } finally {
        await finishUser(bot);
    }
});

test("telegram: валидация сервиса отправки", async () => {
    const admin = await getAdmin();
    const data = await adminLua(admin, `
local send = require("services.telegram.send")
local ok_zero, err_zero = send(0, "текст")
local ok_empty, err_empty = send(555, "")
local ok_long, err_long = send(555, string.rep("a", 5000))
print(tostring(ok_zero) .. " " .. tostring(err_zero))
print(tostring(ok_empty) .. " " .. tostring(err_empty))
print(tostring(ok_long) .. " " .. tostring(err_long))
`, {}, "валидация телеграм");
    assertEqual(data.output[0], "nil telegram.chat_id_invalid", "нулевой chat_id отклонён");
    assertEqual(data.output[1], "nil telegram.text_invalid", "пустой текст отклонён");
    assertEqual(data.output[2], "nil telegram.text_too_long", "длинный текст отклонён");
    assertEqual(readStubTelegram().filter((item) => item.chat_id === 555).length, 0, "невалидные сообщения не отправлены");
});