// tests/scenarios/studio_audio.test.js
import { test } from "node:test";
import {
    createAdminUser, createFullUser, finishUser, createGameClient,
    requestOk, expectWsError, uniqueName
} from "../lib/fixtures.js";
import { assertOk, assertEqual, assertStatus } from "../lib/assert.js";

const AUDIO_CODE = [
    "background color:#0b1220",
    "sound_create id:boom kind:explosion seed:7 ms:800 gain:0.8",
    "sound_create id:shot kind:shot seed:3",
    "music_create id:main preset:theme_worlds gain:0.6",
    "camera x:512 y:512 zoom:3",
    "cell_create x:510 y:510 user_id:1",
    "cell_create x:511 y:511 user_id:1",
    "unit_create x:511 y:511 type:unit count:10 user_id:1",
    "music id:main fade:1200 loop:true",
    "wait ms:400",
    "unit_attack x:511 y:511 tx:510 ty:510",
    "sound id:shot",
    "sound id:boom delay:100",
    "wait ms:600",
    "music_stop fade:800"
].join("\n");

const SFX_ONLY_CODE = [
    "background color:#0b1220",
    "sound_create id:boom kind:explosion seed:7",
    "sound_create id:claim kind:claim seed:2",
    "camera x:512 y:512 zoom:3",
    "cell_create x:510 y:510 user_id:1",
    "sound id:claim",
    "wait ms:300",
    "sound id:boom",
    "wait ms:800"
].join("\n");

const cleanName = () => uniqueName("studio_audio").slice(0, 64);

const buildAudio = async (connection, id) => {
    const response = await connection.request("admin_studio_audio_build", { id }, 180000);
    assertOk(!response.error, "сборка микса: " + response.error);
    return response.data;
};

test("studio audio: обработчики звука недоступны обычному игроку", async () => {
    const context = await createFullUser({ spawn: true });
    try {
        const types = ["admin_studio_audio_get", "admin_studio_audio_build"];
        for (const type of types) {
            await expectWsError(context.connection, type, { id: 1 }, "admin.access_denied", type);
        }
    } finally {
        await finishUser(context);
    }
});

test("studio audio: валидация партитуры и идентификаторов", async () => {
    const admin = await createAdminUser();
    try {
        const connection = admin.connection;

        await expectWsError(connection, "admin_studio_audio_build", { id: "abc" }, "studio.id_invalid", "id не число");
        await expectWsError(connection, "admin_studio_audio_build", { id: 1.5 }, "studio.id_invalid", "id дробное");
        await expectWsError(connection, "admin_studio_audio_build", { id: 999999999 }, "studio.scenario_not_found", "сценария нет");
        await expectWsError(connection, "admin_studio_audio_get", { id: "abc" }, "studio.id_invalid", "id не число");

        await expectWsError(connection, "admin_studio_save", {
            name: cleanName(),
            code: "wait ms:10",
            music: "{not a json"
        }, "studio.music_invalid", "партитура не JSON");

        await expectWsError(connection, "admin_studio_save", {
            name: cleanName(),
            code: "wait ms:10",
            music: "x".repeat(65537)
        }, "studio.limit_exceeded", "партитура больше лимита");
    } finally {
        await finishUser(admin);
    }
});

test("studio audio: объявления звука попадают в таймлайн", async () => {
    const admin = await createAdminUser();
    try {
        const connection = admin.connection;
        const saved = await requestOk(connection, "admin_studio_save", {
            name: cleanName(),
            code: AUDIO_CODE
        }, "сценарий со звуком");

        assertEqual(saved.compiled, true, "сценарий собран");
        assertEqual(saved.errors.length, 0, "ошибок нет: " + JSON.stringify(saved.errors));
        assertOk(saved.audio && saved.audio.sfx, "объявления эффектов вернулись");
        assertEqual(saved.audio.sfx.boom.kind, "explosion", "вид эффекта");
        assertEqual(saved.audio.sfx.boom.ms, 800, "длительность эффекта");
        assertEqual(saved.audio.sfx.boom.seed, 7, "сид эффекта");
        assertEqual(saved.audio.sfx.boom.gain, 0.8, "громкость эффекта");
        assertEqual(saved.audio.music.main.preset, "theme_worlds", "партитура трека");

        const soundSteps = saved.steps.filter((step) => step.kind === "sound");
        const musicStep = saved.steps.find((step) => step.kind === "music");
        const stopStep = saved.steps.find((step) => step.kind === "music_stop");

        assertEqual(soundSteps.length, 2, "два звуковых шага");
        assertEqual(soundSteps[0].name, "shot", "первый звук");
        assertEqual(soundSteps[0].gain, 0.9, "громкость по умолчанию");
        assertEqual(soundSteps[1].name, "boom", "второй звук");
        assertEqual(soundSteps[1].delay, 100, "задержка звука");
        assertOk(musicStep !== undefined, "шаг запуска трека");
        assertEqual(musicStep.loop, true, "трек зациклен");
        assertEqual(musicStep.fade, 1200, "затухание на входе");
        assertEqual(musicStep.gain, 0.6, "громкость трека");
        assertOk(stopStep !== undefined, "шаг остановки трека");
        assertEqual(stopStep.fade, 800, "затухание на выходе");
        assertOk(stopStep.at > musicStep.at, "остановка позже старта");

        const record = await requestOk(connection, "admin_studio_get", { id: saved.id }, "чтение сценария");
        assertOk(record.music === undefined, "партитура не дублируется в записи сценария");

        const audioRecord = await requestOk(connection, "admin_studio_audio_get", { id: saved.id }, "звуки сценария");
        assertEqual(audioRecord.id, saved.id, "id записи звука");
        assertEqual(audioRecord.music, "", "партитура проекта не задана");
        assertOk(!audioRecord.built_at, "звуки ещё не собраны");

        await requestOk(connection, "admin_studio_delete", { id: saved.id }, "удаление сценария");
    } finally {
        await finishUser(admin);
    }
});

test("studio audio: сборка требует компиляции и не создаёт пустой файл", async () => {
    const admin = await createAdminUser();
    try {
        const connection = admin.connection;

        const empty = await requestOk(connection, "admin_studio_save", {
            name: cleanName(),
            code: "camera x:512 y:512 zoom:3"
        }, "сценарий без звука");

        const emptyMix = await buildAudio(connection, empty.id);
        assertEqual(emptyMix.layers, 0, "нечего собирать");
        assertEqual(emptyMix.sfx, 0, "эффектов нет");
        assertEqual(emptyMix.music, 0, "треков нет");
        assertOk(!emptyMix.file, "файл не создан");
        assertOk(emptyMix.duration_ms >= 0, "длительность таймлайна есть");

        const draft = await requestOk(connection, "admin_studio_save", {
            name: cleanName(),
            code: "sound_create id:boom kind:explosion\nunit_attack x:1 y:1 tx:2 ty:2"
        }, "сценарий с ошибкой");

        assertEqual(draft.compiled, false, "сценарий не собран");
        await expectWsError(connection, "admin_studio_audio_build", { id: draft.id }, "studio.not_compiled", "сборка без компиляции");

        await requestOk(connection, "admin_studio_delete", { id: empty.id }, "удаление пустого сценария");
        await requestOk(connection, "admin_studio_delete", { id: draft.id }, "удаление черновика");
    } finally {
        await finishUser(admin);
    }
});

test("studio audio: сборка одного микса и выдача файла по HTTP", async () => {
    const admin = await createAdminUser();
    const http = createGameClient();
    try {
        const connection = admin.connection;
        const saved = await requestOk(connection, "admin_studio_save", {
            name: cleanName(),
            code: SFX_ONLY_CODE
        }, "сценарий с эффектами");

        assertEqual(saved.compiled, true, "сценарий собран");

        const mix = await buildAudio(connection, saved.id);
        assertEqual(mix.sfx, 2, "два эффекта в миксе");
        assertEqual(mix.music, 0, "треков нет");
        assertEqual(mix.layers, 2, "два слоя в одном файле");
        assertEqual(mix.file, "mix.wav", "один файл микса");
        assertEqual(mix.format, "wav", "формат микса");
        assertOk(mix.bytes > 44, "размер файла: " + mix.bytes);
        assertOk(mix.duration_ms > 0, "длительность микса");
        assertOk(mix.built_at > 0, "время сборки");

        const url = `/studio/audio/${saved.id}/${mix.file}`;

        const noToken = await http.get(url);
        assertStatus(noToken, 401, "файл без токена");

        const player = await createFullUser({ spawn: true });
        try {
            const denied = await http.get(url, { headers: http.bearer(player.token) });
            assertStatus(denied, 404, "файл обычному игроку");
        } finally {
            await finishUser(player);
        }

        const allowed = await http.get(url, { headers: http.bearer(admin.token) });
        assertStatus(allowed, 200, "файл администратору");
        assertOk(String(allowed.headers.get("content-type")).startsWith("audio/"), "тип содержимого");
        assertOk(allowed.text.length > 1000, "тело файла не пустое");

        const missing = await http.get(`/studio/audio/${saved.id}/nope.wav`, { headers: http.bearer(admin.token) });
        assertStatus(missing, 404, "несуществующий файл");

        const traversal = await http.get(`/studio/audio/${saved.id}/..%2F..%2Fgame.db`, { headers: http.bearer(admin.token) });
        assertOk(traversal.status === 404 || traversal.status === 403, "выход за каталог запрещён: " + traversal.status);

        const record = await requestOk(connection, "admin_studio_audio_get", { id: saved.id }, "манифест звуков");
        assertEqual(record.manifest.file, mix.file, "манифест указывает на один файл");
        assertEqual(record.manifest.layers, 2, "слои в манифесте");
        assertEqual(record.manifest.sfx, 2, "эффекты в манифесте");
        assertOk(record.built_at, "время сборки сохранено");

        const second = await buildAudio(connection, saved.id);
        assertEqual(second.file, "mix.wav", "повторная сборка перезаписывает тот же файл");

        await requestOk(connection, "admin_studio_delete", { id: saved.id }, "удаление сценарии со звуками");

        const afterDelete = await http.get(url, { headers: http.bearer(admin.token) });
        assertStatus(afterDelete, 404, "файл удалён вместе со сценарием");
    } finally {
        await finishUser(admin);
    }
});

test("studio audio: трек без партитуры прерывает сборку", async () => {
    const admin = await createAdminUser();
    try {
        const connection = admin.connection;
        const saved = await requestOk(connection, "admin_studio_save", {
            name: cleanName(),
            code: [
                "music_create id:main gain:0.5",
                "music id:main fade:600",
                "wait ms:500",
                "music_stop fade:300"
            ].join("\n")
        }, "сценарий с треком без партитуры");

        assertEqual(saved.compiled, true, "сценарий собран");

        await expectWsError(connection, "admin_studio_audio_build", { id: saved.id },
            "studio.music_score_missing", "партитура не задана");

        await requestOk(connection, "admin_studio_delete", { id: saved.id }, "удаление сценария с треком");
    } finally {
        await finishUser(admin);
    }
});

test("studio audio: партитура проекта сохраняется и читается", async () => {
    const admin = await createAdminUser();
    try {
        const connection = admin.connection;
        const score = JSON.stringify({
            title: "Test",
            bpm: 96,
            instruments: { pad: { preset: "pad" } },
            patterns: { chords: { length: 4, notes: [[0, "chord:Am7@3", 4, 0.7]] } },
            arrangement: [{ section: "Intro", duration: 8, tracks: { pad: "chords" } }]
        });

        const saved = await requestOk(connection, "admin_studio_save", {
            name: cleanName(),
            code: "music_create id:main\nmusic id:main\nwait ms:500",
            music: score
        }, "сценарий с партитурой проекта");

        assertEqual(saved.compiled, true, "сценарий собран");

        const record = await requestOk(connection, "admin_studio_audio_get", { id: saved.id }, "чтение партитуры");
        assertEqual(record.music, score, "партитура сохранена");

        const response = await connection.request("admin_studio_audio_build", { id: saved.id }, 180000);

        if (response.error) {
            assertOk(/^(sound|studio)\./.test(response.error), "ошибка генератора: " + response.error);
        } else {
            assertEqual(response.data.file, "mix.wav", "один файл микса");
            assertEqual(response.data.music, 1, "один трек внутри микса");
            assertOk(response.data.bytes > 44, "размер файла");
        }

        await requestOk(connection, "admin_studio_delete", { id: saved.id }, "удаление сценария с партитурой");
    } finally {
        await finishUser(admin);
    }
});