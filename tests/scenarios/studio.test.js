// tests/scenarios/studio.test.js
import { test } from "node:test";
import {
    createFullUser, createAdminUser, finishUser, requestOk, expectWsError, uniqueName
} from "../lib/fixtures.js";
import { assertOk, assertEqual } from "../lib/assert.js";
import { adminQuery } from "../lib/fixtures.js";

const SCENARIO_CODE = [
    "background color:#0b1220",
    "camera x:512 y:512 zoom:3",
    "cell_create x:510 y:510 user_id:1 city_name:\"Рим\"",
    "build_create x:510 y:510 type:capital level:3",
    "cell_create x:511 y:511 user_id:1",
    "unit_create x:511 y:511 type:unit count:120 user_id:1",
    "wait ms:600",
    "camera_pan x:520 y:512 zoom:4.5 ms:1200",
    "cell_create x:520 y:512 user_id:-1",
    "unit_create x:520 y:512 type:tank count:8 user_id:2",
    "unit_attack x:511 y:511 tx:520 ty:512",
    "text text:\"Перелом\" ms:2500 pos:bottom",
    "wait ms:2500"
].join("\n");

const cleanName = () => uniqueName("studio_scn").slice(0, 64);

test("studio: обработчики студии недоступны обычному игроку", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const types = [
            "admin_studio_list", "admin_studio_get", "admin_studio_save",
            "admin_studio_delete", "admin_studio_compile", "admin_studio_steps"
        ];
        for (const type of types) {
            await expectWsError(context.connection, type, {}, "admin.access_denied", type);
        }
    } finally {
        await finishUser(context);
    }
});

test("studio: валидация входных данных", async () => {
    const admin = await createAdminUser();
    try {
        const connection = admin.connection;

        await expectWsError(connection, "admin_studio_save", { name: "", code: "wait" }, "studio.name_invalid", "пустое имя");
        await expectWsError(connection, "admin_studio_save", { name: "x".repeat(65), code: "wait" }, "studio.name_invalid", "имя длиннее 64");
        await expectWsError(connection, "admin_studio_save", { name: "t" }, "studio.code_invalid", "нет кода");
        await expectWsError(connection, "admin_studio_save", { name: "t", code: "" }, "studio.code_invalid", "пустой код");
        await expectWsError(connection, "admin_studio_save", { name: "t", code: "x".repeat(100001) }, "studio.limit_exceeded", "код больше лимита");
        await expectWsError(connection, "admin_studio_save", { name: "t", code: "wait", id: "abc" }, "studio.id_invalid", "id не число");
        await expectWsError(connection, "admin_studio_save", { name: "t", code: "wait", id: 0 }, "studio.id_invalid", "id меньше 1");
        await expectWsError(connection, "admin_studio_save", { name: "t", code: "wait", id: 1.5 }, "studio.id_invalid", "id дробное");
        await expectWsError(connection, "admin_studio_get", { id: "abc" }, "studio.id_invalid", "id не число");
        await expectWsError(connection, "admin_studio_get", { id: 1.5 }, "studio.id_invalid", "id дробное");
        await expectWsError(connection, "admin_studio_get", { id: 999999999 }, "studio.scenario_not_found", "сценарий не найден");
        await expectWsError(connection, "admin_studio_compile", { id: 999999999 }, "studio.scenario_not_found", "компиляция несуществующего");
        await expectWsError(connection, "admin_studio_steps", { id: 999999999 }, "studio.scenario_not_found", "шаги несуществующего");
        await expectWsError(connection, "admin_studio_delete", { id: 999999999 }, "studio.scenario_not_found", "удаление несуществующего");
        await expectWsError(connection, "admin_studio_steps", { id: 1, offset: -1 }, "studio.offset_invalid", "отрицательный offset");
        await expectWsError(connection, "admin_studio_steps", { id: 1, limit: 0 }, "studio.limit_invalid", "лимит 0");
        await expectWsError(connection, "admin_studio_steps", { id: 1, limit: 201 }, "studio.limit_invalid", "лимит больше 200");
    } finally {
        await finishUser(admin);
    }
});

test("studio: сохранение, список, чтение, удаление", async () => {
    const admin = await createAdminUser();
    try {
        const connection = admin.connection;
        const name = cleanName();

        const saved = await requestOk(connection, "admin_studio_save", {
            name,
            description: "интеграционный сценарий",
            code: SCENARIO_CODE
        }, "сохранение сценария");

        assertOk(typeof saved.id === "number" && saved.id >= 1, "id сохранённого сценария");
        assertEqual(saved.created, true, "сценарий создан");
        assertEqual(saved.compiled, true, "сценарий собран");
        assertEqual(saved.errors.length, 0, "ошибок нет");
        assertOk(saved.total > 0, "шаги собраны");
        assertOk(saved.duration > 0, "длительность больше нуля");
        assertOk(Array.isArray(saved.steps) && saved.steps.length > 0, "первая страница шагов");

        const id = saved.id;

        const record = await requestOk(connection, "admin_studio_get", { id }, "чтение сценария");
        assertEqual(record.name, name, "название сценария");
        assertEqual(record.code, SCENARIO_CODE, "код сценария");
        assertEqual(record.description, "интеграционный сценарий", "описание сценария");
        assertEqual(record.created_by, admin.user.id, "автор сценария");
        assertOk(record.compiled_at !== null, "метка компиляции");

        const list = await requestOk(connection, "admin_studio_list", {}, "список сценариев");
        assertOk(Array.isArray(list), "список — массив");
        const item = list.find((entry) => entry.id === id);
        assertOk(item !== undefined, "сценарий в списке");
        assertEqual(item.name, name, "название в списке");
        assertOk(!("code" in item), "код не отдаётся в списке");

        const recompiled = await requestOk(connection, "admin_studio_compile", { id }, "повторная компиляция");
        assertEqual(recompiled.compiled, true, "повторная компиляция успешна");
        assertEqual(recompiled.total, saved.total, "число шагов стабильно");

        const allSteps = [];
        let offset = 0;
        while (offset < recompiled.total) {
            const page = await requestOk(connection, "admin_studio_steps", { id, offset, limit: 100 }, `страница ${offset}`);
            assertEqual(page.offset, offset, "offset страницы");
            allSteps.push(...page.steps);
            offset += page.steps.length;
            if (page.steps.length === 0) break;
        }

        assertEqual(allSteps.length, recompiled.total, "пейджинг покрывает все шаги");

        let previousAt = -1;
        for (const step of allSteps) {
            assertOk(typeof step.at === "number" && step.at >= previousAt, "at монотонно растёт");
            previousAt = step.at;
        }

        const tail = await requestOk(connection, "admin_studio_steps", { id, offset: recompiled.total, limit: 100 }, "страница за концом");
        assertEqual(tail.steps.length, 0, "за концом пусто");

        await requestOk(connection, "admin_studio_delete", { id }, "удаление сценария");
        await expectWsError(connection, "admin_studio_get", { id }, "studio.scenario_not_found", "удалённый сценарий не читается");
    } finally {
        await finishUser(admin);
    }
});

test("studio: ошибки компиляции собираются все сразу", async () => {
    const admin = await createAdminUser();
    try {
        const connection = admin.connection;
        const name = cleanName();

        const badCode = [
            "unknown_action x:1 y:2",
            "cell_create x:5 y:5",
            "cell_create x:5.5 y:5",
            "cell_create x:5000 y:5 user_id:1",
            "build_create x:600 y:600 type:capital",
            "cell_create x:601 y:600 user_id:1",
            "build_create x:601 y:600 type:nope",
            "cell_create x:602 y:600 user_id:1",
            "build_create x:602 y:600 type:fortress level:9",
            "unit_move x:603 y:600 tx:604 ty:600",
            "cell_create x:605 y:600 user_id:1",
            "cell_create x:605 y:600 user_id:2",
            "wait ms:999999"
        ].join("\n");

        const saved = await requestOk(connection, "admin_studio_save", { name, code: badCode }, "сохранение с ошибками");
        assertEqual(saved.compiled, false, "сценарий не собран");
        assertOk(saved.errors.length >= 8, "все ошибки собраны: " + JSON.stringify(saved.errors));
        assertOk(saved.total >= 1 && saved.total <= 3, "успешные шаги посчитаны: " + saved.total);

        const codes = saved.errors.map((item) => item.code);
        assertOk(codes.includes("studio.action_unknown"), "неизвестное действие");
        assertOk(codes.includes("studio.param_missing"), "нет параметра");
        assertOk(codes.includes("studio.param_invalid"), "некорректный параметр");
        assertOk(codes.includes("studio.cell_exists"), "клетка уже есть");
        assertOk(codes.includes("studio.build_type_unknown"), "неизвестный тип здания");
        assertOk(codes.includes("studio.level_invalid"), "уровень больше максимума");
        assertOk(codes.includes("studio.cell_not_found"), "клетки нет");
        assertOk(codes.includes("studio.unit_not_found"), "отряда нет");

        for (const error of saved.errors) {
            assertOk(typeof error.line === "number" && error.line >= 1, "у ошибки есть строка");
        }

        await requestOk(connection, "admin_studio_delete", { id: saved.id }, "удаление сценария с ошибками");
    } finally {
        await finishUser(admin);
    }
});

test("studio: пустой код и превышение лимита строк", async () => {
    const admin = await createAdminUser();
    try {
        const connection = admin.connection;
        const name = cleanName();

        const commentOnly = await requestOk(connection, "admin_studio_save", {
            name,
            code: "# только комментарий\n\n# ещё один"
        }, "сохранение без действий");

        assertEqual(commentOnly.compiled, true, "сценарий без действий собирается");
        assertEqual(commentOnly.total, 0, "шагов нет");
        assertEqual(commentOnly.duration, 0, "длительность нулевая");
        assertEqual(commentOnly.errors.length, 0, "ошибок нет");

        const manyLines = [];
        for (let i = 0; i < 2001; i++) {
            manyLines.push(`wait ms:1`);
        }

        const limited = await requestOk(connection, "admin_studio_save", {
            name: cleanName(),
            code: manyLines.join("\n")
        }, "сохранение слишком длинного сценария");

        assertEqual(limited.compiled, false, "слишком длинный сценарий не собирается");
        assertOk(limited.errors.some((item) => item.code === "studio.limit_exceeded"), "ошибка лимита");

        await requestOk(connection, "admin_studio_delete", { id: commentOnly.id }, "удаление пустого сценария");
        await requestOk(connection, "admin_studio_delete", { id: limited.id }, "удаление длинного сценария");
    } finally {
        await finishUser(admin);
    }
});

test("studio: алиасы действий поддерживаются", async () => {
    const admin = await createAdminUser();
    try {
        const connection = admin.connection;
        const name = cleanName();

        const code = [
            "create_cell x:700 y:700 user_id:1",
            "create_unit x:700 y:700 type:unit count:10 user_id:1",
            "move x:700 y:700 tx:701 ty:700 ms:200",
            "attack x:701 y:700 tx:700 ty:700"
        ].join("\n");

        const saved = await requestOk(connection, "admin_studio_save", { name, code }, "сохранение с алиасами");
        assertEqual(saved.compiled, true, "алиасы разобраны");
        assertEqual(saved.errors.length, 0, "ошибок нет");
        assertOk(saved.total >= 4, "шаги собраны");

        await requestOk(connection, "admin_studio_delete", { id: saved.id }, "удаление сценария с алиасами");
    } finally {
        await finishUser(admin);
    }
});

test("studio: шаги таймлайна несут координаты клеток", async () => {
    const admin = await createAdminUser();
    try {
        const connection = admin.connection;

        const code = [
            "cell_create x:510 y:510 user_id:1 city_name:\"Рим\"",
            "build_create x:510 y:510 type:capital level:3",
            "cell_create x:511 y:511 user_id:1",
            "unit_create x:511 y:511 type:unit count:120 user_id:1",
            "unit_move x:511 y:511 tx:520 ty:512 ms:250",
            "unit_split x:520 y:512 amount:40 tx:521 ty:512",
            "cell_owner x:511 y:511 user_id:2",
            "cell_city x:510 y:510 city_name:\"Рим новый\""
        ].join("\n");

        const saved = await requestOk(connection, "admin_studio_save", { name: cleanName(), code }, "сценарий с координатами");
        assertEqual(saved.compiled, true, "сценарий собран");
        assertEqual(saved.errors.length, 0, "ошибок нет: " + JSON.stringify(saved.errors));

        for (const step of saved.steps) {
            if (!step.cell) continue;
            assertOk(typeof step.cell.x === "number" && typeof step.cell.y === "number",
                `у шага ${step.kind} есть координаты клетки: ` + JSON.stringify(step.cell));
        }

        const created = saved.steps.find((step) => step.kind === "cell_create");
        assertEqual(created.cell.x, 510, "x созданной клетки");
        assertEqual(created.cell.y, 510, "y созданной клетки");

        const building = saved.steps.find((step) => step.kind === "build_create");
        assertEqual(building.cell.x, 510, "x клетки со зданием");
        assertEqual(building.cell.y, 510, "y клетки со зданием");

        const moved = saved.steps.find((step) => step.kind === "unit_move");
        assertEqual(moved.source.x, 511, "x источника перемещения");
        assertEqual(moved.source.y, 511, "y источника перемещения");
        assertEqual(moved.target.x, 520, "x цели перемещения");
        assertEqual(moved.target.y, 512, "y цели перемещения");

        const split = saved.steps.find((step) => step.kind === "unit_split");
        assertEqual(split.cell.x, 520, "x клетки разделения");
        assertEqual(split.cell.y, 512, "y клетки разделения");
        assertEqual(split.target.x, 521, "x отделённого отряда");
        assertEqual(split.target.y, 512, "y отделённого отряда");

        await requestOk(connection, "admin_studio_delete", { id: saved.id }, "удаление сценария с координатами");
    } finally {
        await finishUser(admin);
    }
});

test("studio: компиляция не трогает реальный мир", async () => {
    const admin = await createAdminUser();
    const player = await createFullUser({ spawn: true });
    try {
        const cellsBefore = await adminQuery(admin, "SELECT COUNT(*) AS count FROM cells;", "клетки до");
        const userBefore = await adminQuery(admin, `SELECT count_cells FROM users WHERE id = ${player.user.id};`, "игрок до");

        const code = [
            `cell_create x:800 y:800 user_id:${player.user.id}`,
            `cell_create x:801 y:800 user_id:${player.user.id}`,
            "build_create x:800 y:800 type:capital level:2",
            "unit_create x:801 y:800 type:tank count:50 user_id:1",
            "unit_attack x:801 y:800 tx:800 ty:800",
            "cell_remove x:800 y:800",
            "cell_remove x:801 y:800",
            "clear"
        ].join("\n");

        const saved = await requestOk(admin.connection, "admin_studio_save", {
            name: cleanName(),
            code
        }, "сценарий-мираж");

        assertEqual(saved.compiled, true, "сценарий собран");

        const cellsAfter = await adminQuery(admin, "SELECT COUNT(*) AS count FROM cells;", "клетки после");
        const userAfter = await adminQuery(admin, `SELECT count_cells FROM users WHERE id = ${player.user.id};`, "игрок после");
        const studioCells = await adminQuery(admin, "SELECT COUNT(*) AS count FROM cells WHERE x IN (800, 801) AND y = 800;", "мираж-клетки");

        assertEqual(cellsAfter[0].count, cellsBefore[0].count, "число клеток не изменилось");
        assertEqual(userAfter[0].count_cells, userBefore[0].count_cells, "count_cells игрока не изменился");
        assertEqual(Number(studioCells[0].count), 0, "виртуальные клетки не попали в мир");

        await requestOk(admin.connection, "admin_studio_delete", { id: saved.id }, "удаление сценария-миража");
    } finally {
        await finishUser(admin);
        await finishUser(player);
    }
});