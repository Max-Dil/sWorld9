// tests/scenarios/backup.test.js
import { test } from "node:test";
import { mkdirSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { gameBaseUrl, gameTmpDir, secrets } from "../infra/env.js";
import { assertStatus, assertCode, assertEqual, assertOk } from "../lib/assert.js";

const internalHeaders = { "x-internal-token": secrets.internal };

const getText = async (path, headers = {}) => {
    const response = await fetch(gameBaseUrl + path, { headers });
    const text = await response.text();
    let body = null;
    try {
        body = JSON.parse(text);
    } catch {
        body = text;
    }
    return { status: response.status, body, text, headers: response.headers };
};

const getBytes = async (path, headers = {}) => {
    const response = await fetch(gameBaseUrl + path, { headers });
    const buffer = Buffer.from(await response.arrayBuffer());
    return { status: response.status, buffer, headers: response.headers };
};

const waitSnapshot = async (timeoutMs = 60000) => {
    const started = Date.now();
    let last = null;
    while (Date.now() - started < timeoutMs) {
        const status = await getText("/internal/backup/status", internalHeaders);
        last = status;
        if (status.status === 200 && status.body && typeof status.body.snapshot === "string" && status.body.snapshot.length > 0) {
            return status.body;
        }
        await new Promise((resolve) => setTimeout(resolve, 500));
    }
    throw new Error(`снимок базы не появился за ${timeoutMs} мс, последний ответ: ${JSON.stringify(last && last.body)}`);
};

test("backup: внутренние эндпоинты закрыты токеном", async () => {
    for (const path of ["/internal/backup/status", "/internal/backup/snapshot", "/internal/backup/archive"]) {
        const denied = await getText(path);
        assertStatus(denied, 401, `${path} без токена`);
        assertCode(denied, "common.not_authorized", `${path} без токена`);

        const wrong = await getText(path, { "x-internal-token": "wrong_token" });
        assertStatus(wrong, 401, `${path} с неверным токеном`);
        assertCode(wrong, "common.not_authorized", `${path} с неверным токеном`);
    }
});

test("backup: статус отдаёт готовый снимок базы", async () => {
    const status = await waitSnapshot();
    assertEqual(typeof status.active, "boolean", "поле active");
    assertEqual(typeof status.percent, "number", "поле percent");
    assertEqual(typeof status.pages, "number", "поле pages");
    assertOk(/^game-1-\d{8}-\d{6}\.db$/.test(status.snapshot), `имя снимка: ${status.snapshot}`);
});

test("backup: снимок отдаётся файлом sqlite", async () => {
    const status = await waitSnapshot();
    const snapshot = await getBytes("/internal/backup/snapshot", internalHeaders);
    assertStatus(snapshot, 200, "скачивание снимка");
    assertEqual(snapshot.headers.get("content-type"), "application/octet-stream", "content-type снимка");
    assertOk(
        (snapshot.headers.get("content-disposition") || "").includes(status.snapshot),
        "content-disposition содержит имя снимка"
    );
    assertEqual(snapshot.buffer.subarray(0, 15).toString("latin1"), "SQLite format 3", "сигнатура sqlite в снимке");
});

test("backup: архив содержит базу и каталог data", async () => {
    await waitSnapshot();

    const dataDir = join(gameTmpDir, "data");
    mkdirSync(dataDir, { recursive: true });
    writeFileSync(join(dataDir, "backup_probe.txt"), "probe");

    const archive = await getBytes("/internal/backup/archive", internalHeaders);
    assertStatus(archive, 200, "скачивание архива");
    assertEqual(archive.headers.get("content-type"), "application/zip", "content-type архива");
    assertEqual(archive.buffer.subarray(0, 2).toString("latin1"), "PK", "сигнатура zip");

    const listing = archive.buffer.toString("latin1");
    for (const entry of ["game.db", "meta.json", "data/backup_probe.txt"]) {
        assertOk(listing.includes(entry), `в архиве есть ${entry}`);
    }

    const repeated = await getBytes("/internal/backup/archive", internalHeaders);
    assertStatus(repeated, 200, "повторное скачивание архива");
    assertEqual(repeated.buffer.length, archive.buffer.length, "архив переиспользуется без пересборки");
});
