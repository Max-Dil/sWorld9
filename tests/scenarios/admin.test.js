// tests/scenarios/admin.test.js
import { test } from "node:test";
import { existsSync } from "node:fs";
import { join } from "node:path";
import { repoRoot } from "../infra/env.js";
import {
    createFullUser, finishUser, createAdminUser, requestOk, expectWsError, takeEvent, uniqueName, getState
} from "../lib/fixtures.js";
import { assertOk, assertEqual } from "../lib/assert.js";

const waitClosed = async (connection) => {
    const deadline = Date.now() + 5000;
    while (!connection.closed && Date.now() < deadline) {
        await new Promise((resolve) => setTimeout(resolve, 20));
    }
    assertEqual(connection.closed, true, "соединение закрыто сервером");
};

const ADMIN_TYPES = [
    "admin_online", "admin_kick", "admin_notify", "admin_login_as", "admin_login_code", "admin_lua_run",
    "admin_sql_run", "admin_scripts_list", "admin_scripts_get", "admin_scripts_save", "admin_scripts_delete"
];

test("admin: обработчики администратора недоступны обычному игроку", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        for (const type of ADMIN_TYPES) {
            await expectWsError(context.connection, type, {}, "admin.access_denied", type);
        }
    } finally {
        await finishUser(context);
    }
});

test("admin: список игроков в сети", async () => {
    const admin = await createAdminUser();
    const player = await createFullUser({ spawn: true });
    try {
        const connection = admin.connection;
        await expectWsError(connection, "admin_online", { page: 0 }, "admin.page_invalid", "страница 0");
        await expectWsError(connection, "admin_online", { page: "1" }, "admin.page_invalid", "страница не число");
        await expectWsError(connection, "admin_online", { limit: 0 }, "admin.limit_invalid", "лимит 0");
        await expectWsError(connection, "admin_online", { limit: 101 }, "admin.limit_invalid", "лимит больше 100");
        await expectWsError(connection, "admin_online", { query: 123 }, "admin.query_invalid", "запрос не строка");
        await expectWsError(connection, "admin_online", { query: "x".repeat(65) }, "admin.query_invalid", "запрос длиннее 64 символов");

        const online = await requestOk(connection, "admin_online", {}, "список онлайн");
        assertEqual(typeof online.count, "number", "число подключений");
        assertEqual(online.page, 1, "страница по умолчанию");
        assertEqual(online.limit, 50, "лимит по умолчанию");
        assertOk(online.pages >= 1, "число страниц");
        assertEqual(online.admin_username, admin.credentials.username, "имя администратора");
        const row = online.users.find((user) => user.user_id === player.user.id);
        assertOk(row !== undefined, "игрок в списке онлайн");
        assertEqual(row.username, player.credentials.username, "имя игрока");
        assertEqual(typeof row.ip, "string", "адрес игрока");
        assertOk(row.online >= 0, "время онлайн");
        assertOk(!online.users.some((user) => user.user_id === admin.user.id), "администраторы исключены из списка");

        const found = await requestOk(connection, "admin_online", { query: player.credentials.username }, "поиск игрока");
        assertEqual(found.total, 1, "найден один игрок");
        assertEqual(found.users[0].user_id, player.user.id, "id найденного игрока");
        const nothing = await requestOk(connection, "admin_online", { query: "zzz_nobody_98765" }, "поиск без результата");
        assertEqual(nothing.total, 0, "ничего не найдено");
        const clamped = await requestOk(connection, "admin_online", { page: 99, limit: 1 }, "страница за пределами");
        assertEqual(clamped.page, clamped.pages, "страница ограничена последней");
    } finally {
        await finishUser(admin);
        await finishUser(player);
    }
});

test("admin: уведомление игроку", async () => {
    const admin = await createAdminUser();
    const player = await createFullUser({ spawn: true });
    try {
        const connection = admin.connection;
        await expectWsError(connection, "admin_notify", { user_id: "abc", text: "hi" }, "user.id_invalid", "id игрока не число");
        await expectWsError(connection, "admin_notify", { user_id: player.user.id, text: "" }, "admin.notify_text_invalid", "пустой текст");
        await expectWsError(connection, "admin_notify", { user_id: player.user.id, text: "x".repeat(4001) }, "admin.notify_text_invalid", "текст длиннее 4000 символов");
        await expectWsError(connection, "admin_notify", { user_id: 99999999, text: "hi" }, "admin.user_not_online", "игрок не в сети");
        await requestOk(connection, "admin_notify", { user_id: player.user.id, text: "Проверка связи" }, "уведомление");
        const push = await takeEvent(player.connection, "admin_notify");
        assertEqual(push.data, "Проверка связи", "текст уведомления");
    } finally {
        await finishUser(admin);
        await finishUser(player);
    }
});

test("admin: отключение игрока от игры", async () => {
    const admin = await createAdminUser();
    const player = await createFullUser({ spawn: true });
    try {
        const connection = admin.connection;
        await expectWsError(connection, "admin_kick", { user_id: 1.5 }, "user.id_invalid", "дробный id");
        await expectWsError(connection, "admin_kick", { user_id: 99999999 }, "admin.user_not_online", "игрок не в сети");
        await requestOk(connection, "admin_kick", { user_id: player.user.id }, "отключение игрока");
        await waitClosed(player.connection);
        assertEqual(player.connection.closeInfo.code, 4004, "код закрытия");
        assertEqual(player.connection.closeInfo.reason, "admin_kick", "причина закрытия");
        await expectWsError(connection, "admin_kick", { user_id: player.user.id }, "admin.user_not_online", "повторное отключение");
        await expectWsError(connection, "admin_notify", { user_id: player.user.id, text: "hi" }, "admin.user_not_online", "уведомление отключённому");
    } finally {
        await finishUser(admin);
        await finishUser(player);
    }
});

test("admin: вход в аккаунт игрока по одноразовому коду", async () => {
    const admin = await createAdminUser();
    const other = await createAdminUser();
    const player = await createFullUser({ spawn: true });
    try {
        const connection = admin.connection;
        await expectWsError(connection, "admin_login_as", { user_id: "abc" }, "user.id_invalid", "id игрока не число");
        await expectWsError(connection, "admin_login_as", { user_id: admin.user.id }, "admin.login_as_self", "вход в свой аккаунт");
        await expectWsError(connection, "admin_login_as", { user_id: 99999999 }, "admin.user_not_online", "игрок не в сети");
        await expectWsError(connection, "admin_login_as", { user_id: player.user.id, incognito: "yes" }, "admin.incognito_invalid", "флаг инкогнито не булев");
        await expectWsError(connection, "admin_login_code", { code: 123 }, "admin.login_code_invalid", "код не строка");
        await expectWsError(connection, "admin_login_code", { code: "A_fake_code" }, "admin.login_code_invalid", "несуществующий код");

        const code = await requestOk(connection, "admin_login_as", { user_id: player.user.id }, "выдача кода входа");
        assertEqual(typeof code, "string", "код входа — строка");
        assertOk(code.startsWith("A") && code.length === 37, `формат кода входа: ${code}`);
        await expectWsError(other.connection, "admin_login_code", { code }, "admin.access_denied", "чужой код входа");
        await requestOk(connection, "admin_login_code", { code }, "вход по коду");
        const state = await getState(connection, "данные после входа в аккаунт");
        assertEqual(state.id, player.user.id, "соединение администратора работает от имени игрока");
        assertEqual(state.username, player.credentials.username, "имя игрока после входа");
        await expectWsError(connection, "admin_login_as", { user_id: player.user.id }, "admin.already_impersonating", "повторный вход в аккаунт");
        await expectWsError(connection, "admin_login_code", { code }, "admin.already_impersonating", "повторное использование кода");
        assertOk(Array.isArray((await requestOk(connection, "admin_online", {}, "список онлайн в режиме инкогнито")).users), "админ-обработчики доступны в режиме инкогнито");
    } finally {
        await finishUser(admin);
        await finishUser(other);
        await finishUser(player);
    }
});

test("admin: вход в аккаунт без режима инкогнито", async () => {
    const admin = await createAdminUser();
    const player = await createFullUser({ spawn: true });
    try {
        const connection = admin.connection;
        const code = await requestOk(connection, "admin_login_as", { user_id: player.user.id, incognito: false }, "выдача кода входа");
        await requestOk(connection, "admin_login_code", { code }, "вход по коду");
        const state = await getState(connection, "данные после входа в аккаунт");
        assertEqual(state.id, player.user.id, "соединение работает от имени игрока");
        await expectWsError(connection, "admin_online", {}, "admin.access_denied", "вне инкогнито админ-обработчики недоступны");
    } finally {
        await finishUser(admin);
        await finishUser(player);
    }
});

test("admin: выполнение lua-кода", async () => {
    const admin = await createAdminUser();
    try {
        const connection = admin.connection;
        await expectWsError(connection, "admin_lua_run", { code: "" }, "admin.code_invalid", "пустой код");
        await expectWsError(connection, "admin_lua_run", { code: 123 }, "admin.code_invalid", "код не строка");
        await expectWsError(connection, "admin_lua_run", { code: "return 1", params: "x" }, "admin.params_invalid", "параметры не таблица");

        const sum = await requestOk(connection, "admin_lua_run", { code: "return params.a + params.b", params: { a: 2, b: 3 } }, "сумма");
        assertEqual(sum.ok, true, "скрипт выполнен");
        assertEqual(sum.output[sum.output.length - 1], "return: 5", "возвращённое значение в выводе");
        assertEqual(typeof sum.duration, "number", "время выполнения");

        const logged = await requestOk(connection, "admin_lua_run", { code: "log('x', 1); print('y'); params.note = 'changed'; return params.note", params: { note: "initial" } }, "вывод");
        assertEqual(logged.output.join("|"), "x 1|y|return: changed", "вывод log, print и изменённых параметров");

        const failed = await requestOk(connection, "admin_lua_run", { code: "error('boom')", params: {} }, "ошибка выполнения");
        assertEqual(failed.ok, false, "ошибка выполнения отмечена");
        assertOk(String(failed.error).includes("boom"), `текст ошибки: ${failed.error}`);

        const broken = await requestOk(connection, "admin_lua_run", { code: "return (", params: {} }, "синтаксическая ошибка");
        assertEqual(broken.ok, false, "синтаксическая ошибка отмечена");
        assertOk(typeof broken.error === "string" && broken.error.length > 0, "текст синтаксической ошибки");

        const services = await requestOk(connection, "admin_lua_run", { code: "local get_key = require('services.user.get_key'); return get_key(params.user_id, 'username')", params: { user_id: admin.user.id } }, "вызов сервиса");
        assertEqual(services.ok, true, "сервисы доступны из скрипта");
        assertEqual(services.output[services.output.length - 1], `return: ${admin.credentials.username}`, "сервис вернул имя игрока");
    } finally {
        await finishUser(admin);
    }
});

test("admin: выполнение sql-запросов", async () => {
    const admin = await createAdminUser();
    try {
        const connection = admin.connection;
        await expectWsError(connection, "admin_sql_run", { code: "" }, "admin.code_invalid", "пустой запрос");
        await expectWsError(connection, "admin_sql_run", { code: 123 }, "admin.code_invalid", "запрос не строка");

        const select = await requestOk(connection, "admin_sql_run", { code: "SELECT 1 AS one, 'a' AS letter, NULL AS empty" }, "select");
        assertEqual(select.ok, true, "запрос выполнен");
        assertEqual(select.columns.join(","), "one,letter,empty", "колонки результата");
        assertEqual(select.n_rows, 1, "одна строка");
        assertEqual(select.rows[0].join(","), "1,a,NULL", "значения строки");
        assertEqual(typeof select.duration, "number", "время выполнения");

        const several = await requestOk(connection, "admin_sql_run", { code: "SELECT 1; SELECT 2;" }, "несколько запросов");
        assertEqual(several.n_rows, 2, "две строки от двух запросов");

        const broken = await requestOk(connection, "admin_sql_run", { code: "SELEC bogus" }, "ошибочный запрос");
        assertEqual(broken.ok, false, "ошибка запроса отмечена");
        assertOk(typeof broken.error === "string" && broken.error.length > 0, "текст ошибки запроса");
    } finally {
        await finishUser(admin);
    }
});

test("admin: сохранённые скрипты", async () => {
    const admin = await createAdminUser();
    const luaId = uniqueName("it-script").replace("_", "-");
    const sqlId = uniqueName("it-query").replace("_", "-");
    const ids = [];
    try {
        const connection = admin.connection;
        await expectWsError(connection, "admin_scripts_list", { kind: "js" }, "admin.kind_invalid", "неизвестный вид");
        const luaList = await requestOk(connection, "admin_scripts_list", { kind: "lua" }, "список lua-скриптов");
        assertOk(Array.isArray(luaList), "список lua-скриптов — массив");
        const sqlList = await requestOk(connection, "admin_scripts_list", { kind: "sql" }, "список sql-скриптов");
        assertOk(Array.isArray(sqlList), "список sql-скриптов — массив");
        await expectWsError(connection, "admin_scripts_get", { id: 123 }, "admin.id_invalid", "id не строка");
        await expectWsError(connection, "admin_scripts_get", { id: "../etc/passwd" }, "admin.id_invalid", "id с недопустимыми символами");
        await expectWsError(connection, "admin_scripts_get", { id: "it-no-such-script" }, "admin.script_not_found", "несуществующий скрипт");
        await expectWsError(connection, "admin_scripts_delete", { id: "it-no-such-script" }, "admin.script_not_found", "удаление несуществующего скрипта");

        const base = { kind: "lua", code: "return params.amount * 2" };
        await expectWsError(connection, "admin_scripts_save", { kind: "lua", code: "return 1" }, "admin.name_invalid", "нет имени");
        await expectWsError(connection, "admin_scripts_save", { ...base, name: "t", description: 5 }, "admin.description_invalid", "описание не строка");
        await expectWsError(connection, "admin_scripts_save", { kind: "lua", name: "t" }, "admin.code_invalid", "нет кода");
        await expectWsError(connection, "admin_scripts_save", { ...base, name: "t", id: "bad id!" }, "admin.id_invalid", "id с недопустимыми символами");
        await expectWsError(connection, "admin_scripts_save", { ...base, name: "t" }, "admin.type_invalid", "нет типа скрипта");
        await expectWsError(connection, "admin_scripts_save", { ...base, name: "t", script_type: "module" }, "admin.type_invalid", "неизвестный тип скрипта");
        await expectWsError(connection, "admin_scripts_save", { kind: "sql", name: "t", code: "SELECT 1", id: "bad id!" }, "admin.id_invalid", "id с недопустимыми символами");

        const saved = await requestOk(connection, "admin_scripts_save", { ...base, id: luaId, name: "IT test block", description: "из интеграционных тестов", script_type: "block" }, "сохранение блока");
        ids.push(luaId);
        assertEqual(saved.id, luaId, "id сохранённого блока");
        assertEqual(typeof saved.updated, "number", "время сохранения");
        assertEqual(saved.params.join(","), "amount", "параметры блока извлечены из кода");
        assertOk(existsSync(join(repoRoot, "game", "scripts", `${luaId}.json`)), "файл скрипта создан");
        let record = await requestOk(connection, "admin_scripts_get", { id: luaId }, "чтение блока");
        assertEqual(record.kind, "lua", "вид скрипта");
        assertEqual(record.type, "block", "тип скрипта");
        assertEqual(record.name, "IT test block", "имя скрипта");
        assertEqual(record.description, "из интеграционных тестов", "описание скрипта");
        assertEqual(record.code, base.code, "код скрипта");
        assertOk((await requestOk(connection, "admin_scripts_list", { kind: "lua" }, "список lua-скриптов")).some((item) => item.id === luaId), "блок в списке скриптов");

        await requestOk(connection, "admin_scripts_save", { ...base, id: luaId, name: "IT test script", script_type: "script" }, "обновление скрипта");
        record = await requestOk(connection, "admin_scripts_get", { id: luaId }, "чтение после обновления");
        assertEqual(record.type, "script", "тип скрипта обновлён");
        assertEqual(record.name, "IT test script", "имя скрипта обновлено");

        await requestOk(connection, "admin_scripts_save", { kind: "sql", id: sqlId, name: "IT test query", code: "SELECT 1 AS one" }, "сохранение запроса");
        ids.push(sqlId);
        record = await requestOk(connection, "admin_scripts_get", { id: sqlId }, "чтение запроса");
        assertEqual(record.kind, "sql", "вид запроса");
        assertEqual(record.code, "SELECT 1 AS one", "текст запроса");
        assertOk((await requestOk(connection, "admin_scripts_list", { kind: "sql" }, "список sql-скриптов")).some((item) => item.id === sqlId), "запрос в списке sql-скриптов");

        for (const id of ids) {
            await requestOk(connection, "admin_scripts_delete", { id }, `удаление ${id}`);
        }
        ids.length = 0;
        await expectWsError(connection, "admin_scripts_get", { id: luaId }, "admin.script_not_found", "удалённый скрипт не читается");
        assertEqual(existsSync(join(repoRoot, "game", "scripts", `${luaId}.json`)), false, "файл скрипта удалён");
    } finally {
        for (const id of ids) {
            await admin.connection.request("admin_scripts_delete", { id });
        }
        await finishUser(admin);
    }
});

test("admin: лимит размера сообщения выше, чем у игрока", async () => {
    const admin = await createAdminUser();
    const player = await createFullUser({ spawn: true });
    try {
        const oversized = "return 1" + " ".repeat(20000);
        const result = await requestOk(admin.connection, "admin_lua_run", { code: oversized }, "большое сообщение администратора");
        assertEqual(result.ok, true, "администратор может отправить сообщение больше 8192 байт");

        await player.connection.sendOnly("user_camera", { x: 0, y: 0, scale: 1, width: 1, height: 1, note: "x".repeat(9000) }, 1000);
        const small = player.connection.events.find((event) => event && event.error === "ws.message_too_large");
        assertOk(small !== undefined, "сообщение игрока больше 8192 байт отклонено");

        await admin.connection.sendOnly("admin_lua_run", { code: "return 1" + " ".repeat(140000) }, 1500);
        const large = admin.connection.events.find((event) => event && event.error === "ws.message_too_large");
        assertOk(large !== undefined, "сообщение администратора больше 131072 байт отклонено");
    } finally {
        await finishUser(admin);
        await finishUser(player);
    }
});