// tests/run.js
import { spawnSync } from "node:child_process";
import { readdirSync, readFileSync, existsSync, statSync } from "node:fs";
import { join, basename, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import {
    prepareTmp, writeTestEnvs, restoreEnvs, ports, mainBaseUrl, gameBaseUrl, logsDir, tcpProbe
} from "./infra/env.js";
import { startDb, stopDb } from "./infra/compose.js";
import { startService, stopService, serviceDir, serviceLog, serviceLuaLogs, waitHttp } from "./infra/process.js";
import { startStubs, stopStubs } from "./infra/stubs.js";
import { registerCleanup, runCleanup, installSignalHandlers } from "./infra/cleanup.js";

const thisDir = dirname(fileURLToPath(import.meta.url));
const scenariosDir = join(thisDir, "scenarios");

const discoverScenarios = () => {
    if (!existsSync(scenariosDir)) return [];
    return readdirSync(scenariosDir)
        .filter((file) => file.endsWith(".test.js"))
        .sort()
        .map((file) => ({ name: basename(file, ".test.js"), file: join(scenariosDir, file) }));
};

const skippedDirs = new Set(["node_modules", "tmp"]);

const collectJsFiles = (dir) => {
    const out = [];
    for (const entry of readdirSync(dir)) {
        if (skippedDirs.has(entry)) continue;
        const full = join(dir, entry);
        if (statSync(full).isDirectory()) out.push(...collectJsFiles(full));
        else if (entry.endsWith(".js")) out.push(full);
    }
    return out;
};

const syntaxCheck = () => {
    const files = collectJsFiles(thisDir);
    const failed = [];
    for (const file of files) {
        const r = spawnSync("node", ["--check", file], { encoding: "utf8", windowsHide: true });
        if (r.status !== 0) failed.push({ file, output: (r.stderr || r.stdout || "").trim() });
    }
    if (failed.length > 0) {
        const details = failed.map((f) => `  ${f.file}\n${f.output}`).join("\n");
        throw new Error(`node --check нашёл синтаксические ошибки:\n${details}`);
    }
    return files.length;
};

const tail = (file, lines = 30) => {
    try {
        if (!existsSync(file)) return null;
        const content = readFileSync(file, "utf8").trimEnd();
        if (!content) return null;
        return content.split(/\r?\n/).slice(-lines).join("\n");
    } catch {
        return null;
    }
};

const printFailDiagnostics = () => {
    const sources = [
        ...[serviceLog("main"), serviceLog("game")].map((file) => ["stdout", file]),
        ...serviceLuaLogs("main").map((file) => ["main", file]),
        ...serviceLuaLogs("game").map((file) => ["game", file])
    ];
    for (const [label, file] of sources) {
        const text = tail(file);
        if (text) {
            console.log(`\n----- ${label}: ${file} (последние 30 строк) -----`);
            console.log(text);
        }
    }
};

const runScenario = (scenario) => {
    console.log(`\n===== сценарий ${scenario.name} =====`);
    const r = spawnSync("node", ["--test", scenario.file], {
        encoding: "utf8",
        cwd: thisDir,
        timeout: 180000,
        killSignal: "SIGKILL",
        windowsHide: true
    });
    const output = (r.stdout || "") + (r.stderr || "");
    const failed = r.status !== 0 || /(^|\n)not ok /.test(output) || r.error;
    if (r.error && r.error.code === "ETIMEDOUT") {
        return { name: scenario.name, ok: false, output: output + "\n(таймаут сценария 180 с)" };
    }
    return { name: scenario.name, ok: !failed, output };
};

const parseArgs = () => {
    const args = process.argv.slice(2);
    const options = { keep: false, list: false, selected: [] };
    for (const arg of args) {
        if (arg === "--keep") options.keep = true;
        else if (arg === "--list") options.list = true;
        else options.selected.push(arg);
    }
    return options;
};

const stubUsage = () => {
    const count = (file) => {
        try {
            if (!existsSync(file)) return 0;
            return readFileSync(file, "utf8").split("\n").filter((line) => line.trim() !== "").length;
        } catch {
            return 0;
        }
    };
    return {
        captcha: count(join(logsDir, "captcha_stub.log")),
        email: count(join(logsDir, "email_stub.log"))
    };
};

const assertPortsFree = async () => {
    const busy = [];
    const names = { [ports.mainHttp]: "main", [ports.gameHttp]: "game", [ports.captchaStub]: "captcha-stub", [ports.emailStub]: "email-stub" };
    for (const port of Object.keys(names)) {
        if (await tcpProbe(Number(port))) busy.push(`${names[port]}:${port}`);
    }
    if (busy.length > 0) {
        throw new Error(`Порты тестового стенда уже заняты (${busy.join(", ")}). Вероятно, работает другой прогон tests/ или не завершён предыдущий. Остановите его и повторите.`);
    }
};

const main = async () => {
    const options = parseArgs();
    const scenarios = discoverScenarios();

    if (options.list) {
        console.log("Сценарии:");
        for (const scenario of scenarios) console.log(`  ${scenario.name}`);
        if (scenarios.length === 0) console.log("  (пока нет сценариев в tests/scenarios)");
        return 0;
    }

    const unknown = options.selected.filter((name) => !scenarios.some((s) => s.name === name));
    if (unknown.length > 0) {
        console.error(`Неизвестные сценарии: ${unknown.join(", ")}. Доступны: ${scenarios.map((s) => s.name).join(", ")}`);
        return 2;
    }

    installSignalHandlers();

    let syntaxFiles = 0;
    const services = [];

    registerCleanup(async () => restoreEnvs(), "восстановление .env");
    registerCleanup(async () => stopDb(), "остановка контейнеров БД");
    registerCleanup(async () => stopStubs(), "остановка стабов");
    registerCleanup(async () => {
        for (const service of services.reverse()) await stopService(service);
    }, "остановка сервисов");

    try {
        console.log(`[1/6] Синтаксис: node --check по tests/...`);
        syntaxFiles = syntaxCheck();
        console.log(`      OK: ${syntaxFiles} файлов`);

        await assertPortsFree();

        console.log("[2/6] Подготовка tmp и генерация .env...");
        prepareTmp();
        writeTestEnvs();

        console.log(`[3/6] Контейнеры БД (postgres:${ports.postgres}, redis:${ports.redis})...`);
        await startDb();

        console.log(`[4/6] Стабы captcha:${ports.captchaStub} email:${ports.emailStub}...`);
        await startStubs(ports.captchaStub, ports.emailStub);

        console.log(`[5/6] Сервисы main:${ports.mainHttp} game:${ports.gameHttp}...`);
        services.push(startService("main", serviceDir("main"), ports.mainHttp, serviceLog("main")));
        await waitHttp(`${mainBaseUrl}/server/all`, 45000, "main");
        services.push(startService("game", serviceDir("game"), ports.gameHttp, serviceLog("game")));
        await waitHttp(`${gameBaseUrl}/game/online`, 45000, "game");

        const selected = options.selected.length > 0
            ? scenarios.filter((s) => options.selected.includes(s.name))
            : scenarios;

        if (selected.length === 0) {
            console.log("[6/6] Сценариев нет — стенд поднят и проверен, teardown...");
        } else {
            console.log("[6/6] Прогон сценариев (строго последовательно)...");
        }

        const results = [];
        for (const scenario of selected) {
            results.push(runScenario(scenario));
        }

        console.log("\n========== ОТЧЁТ ==========");
        let failedCount = 0;
        for (const result of results) {
            console.log(`${result.ok ? "PASS" : "FAIL"}  ${result.name}`);
            if (!result.ok) {
                failedCount += 1;
                console.log(result.output.trimEnd());
            }
        }
        const usage = stubUsage();
        console.log(`\nИтого: ${results.length - failedCount}/${results.length} прошло. Стабы: captcha=${usage.captcha}, email=${usage.email}`);

        if (failedCount > 0) printFailDiagnostics();

        if (options.keep) {
            console.log("\n--keep: стенд оставлен запущенным (env-файлы подменены, стабы активны).");
            console.log(`main: ${mainBaseUrl}, game: ${gameBaseUrl}`);
            console.log("Логи: tests/tmp/logs/. Для завершения прервать процесс (Ctrl+C).");
            return failedCount > 0 ? 1 : 0;
        }
        return failedCount > 0 ? 1 : 0;
    } catch (err) {
        console.error(`\nСтенд не поднят: ${err.message}`);
        printFailDiagnostics();
        return 1;
    } finally {
        if (!options.keep) {
            console.log("\nTeardown...");
            await runCleanup("run end");
            console.log("Teardown завершён.");
        }
    }
};

process.exitCode = await main();