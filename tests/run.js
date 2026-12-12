// tests/run.js
import { spawnSync } from "node:child_process";
import { readdirSync, readFileSync, existsSync, statSync } from "node:fs";
import { join, basename, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import {
    prepareTmp, writeTestEnvs, restoreEnvs, ports, mainBaseUrl, gameBaseUrl, logsDir, tcpProbe, repoRoot
} from "./infra/env.js";
import { startDb, stopDb } from "./infra/compose.js";
import { startService, stopService, serviceDir, serviceLog, serviceLuaLogs, waitHttp } from "./infra/process.js";
import { startStubs, stopStubs } from "./infra/stubs.js";
import { registerCleanup, runCleanup, installSignalHandlers } from "./infra/cleanup.js";
import { groups, groupNames, scenariosWithoutGroup, mapPathsToGroups } from "./groups.js";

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
    const options = {
        keep: false, list: false, groupsList: false, plan: false, failFast: false,
        changed: false, selected: [], groups: [], error: null
    };
    for (let i = 0; i < args.length; i += 1) {
        const arg = args[i];
        if (arg === "--keep") options.keep = true;
        else if (arg === "--list") options.list = true;
        else if (arg === "--groups") options.groupsList = true;
        else if (arg === "--plan") options.plan = true;
        else if (arg === "--fail-fast") options.failFast = true;
        else if (arg === "--changed") options.changed = true;
        else if (arg === "--group" || arg === "-g") {
            const value = args[i + 1];
            if (!value || value.startsWith("-")) {
                options.error = `Ключ ${arg} требует имя группы. Список групп: node tests/run.js --groups`;
                return options;
            }
            options.groups.push(...value.split(",").filter((name) => name !== ""));
            i += 1;
        } else if (arg.startsWith("--group=") || arg.startsWith("-g=")) {
            options.groups.push(...arg.slice(arg.indexOf("=") + 1).split(",").filter((name) => name !== ""));
        } else if (arg.startsWith("-")) {
            options.error = `Неизвестный ключ ${arg}. Ключи: --list, --groups, --group <имя>, --changed, --plan, --fail-fast, --keep`;
            return options;
        } else options.selected.push(arg);
    }
    return options;
};

const validateGroups = (scenarios) => {
    const known = new Set(scenarios.map((scenario) => scenario.name));
    const problems = [];
    for (const name of groupNames) {
        if (name === "all") continue;
        for (const scenario of groups[name].scenarios) {
            if (!known.has(scenario)) problems.push(`группа ${name}: сценарий ${scenario} не найден в tests/scenarios`);
        }
    }
    return problems;
};

const printGroups = (scenarios) => {
    console.log("Группы (tests/groups.js):");
    for (const name of groupNames) {
        const group = groups[name];
        const list = name === "all" ? scenarios.map((scenario) => scenario.name) : group.scenarios;
        console.log(`\n  ${name} — ${group.title}`);
        console.log(`    сценарии (${list.length}): ${list.join(", ") || "(нет)"}`);
        if (group.areas.length > 0) console.log(`    пути: ${group.areas.join(", ")}`);
    }
    const orphan = scenariosWithoutGroup(scenarios.map((scenario) => scenario.name));
    if (orphan.length > 0) {
        console.log(`\nВнимание: сценарии вне групп: ${orphan.join(", ")}. Добавьте их в tests/groups.js, иначе --group их не запустит.`);
    }
};

const changedPaths = () => {
    const result = spawnSync("git", ["status", "--porcelain"], { cwd: repoRoot, encoding: "utf8", windowsHide: true });
    if (result.status !== 0) return null;
    const paths = [];
    for (const line of (result.stdout || "").split(/\r?\n/)) {
        if (line.trim() === "") continue;
        const rest = line.slice(3).trim();
        const renamed = rest.split(" -> ");
        paths.push(renamed[renamed.length - 1].replace(/^"(.*)"$/, "$1"));
    }
    return paths;
};

const resolveSelection = (options, scenarios) => {
    const names = scenarios.map((scenario) => scenario.name);
    const selected = new Set();
    const used = new Set();
    const notes = [];

    const unknownScenarios = options.selected.filter((name) => !names.includes(name));
    if (unknownScenarios.length > 0) {
        return { error: `Неизвестные сценарии: ${unknownScenarios.join(", ")}. Доступны: ${names.join(", ")}` };
    }
    const unknownGroups = options.groups.filter((name) => groups[name] === undefined);
    if (unknownGroups.length > 0) {
        return { error: `Неизвестные группы: ${unknownGroups.join(", ")}. Доступны: ${groupNames.join(", ")}` };
    }

    for (const name of options.selected) selected.add(name);
    for (const name of options.groups) {
        used.add(name);
        if (name === "all") {
            for (const scenario of names) selected.add(scenario);
        } else {
            for (const scenario of groups[name].scenarios) selected.add(scenario);
        }
    }

    if (options.changed) {
        const paths = changedPaths();
        if (paths === null) {
            return { error: "Не удалось получить git status: проверьте, что команда git доступна и репозиторий не повреждён" };
        }
        const mapped = mapPathsToGroups(paths, names);
        if (mapped.unknown.length > 0) {
            for (const scenario of names) selected.add(scenario);
            used.add("all");
            notes.push(`Не удалось сопоставить пути с группами: ${mapped.unknown.join(", ")}. Запускаются все сценарии.`);
        }
        if (mapped.global.length > 0) {
            for (const scenario of names) selected.add(scenario);
            used.add("all");
            notes.push(`--changed: изменены общие файлы (${mapped.global.join(", ")}): запускаются все сценарии.`);
        }
        for (const name of mapped.groups) {
            used.add(name);
            for (const scenario of groups[name].scenarios) selected.add(scenario);
        }
        for (const scenario of mapped.scenarios) selected.add(scenario);
        if (mapped.groups.length === 0 && mapped.scenarios.length === 0 && mapped.unknown.length === 0) {
            if (selected.size === 0) {
                notes.push("git status пуст или изменены только файлы вне кода: прогон не требуется.");
                return { scenarios: [], groups: [], notes, empty: true };
            }
            notes.push("git status пуст или изменены только файлы вне кода: запускаются только указанные группы и сценарии.");
        } else if (mapped.unknown.length === 0 && mapped.global.length === 0) {
            notes.push(`--changed: изменено путей ${paths.length}, группы: ${mapped.groups.length > 0 ? mapped.groups.join(", ") : "нет"}`);
        }
    }

    if (options.selected.length === 0 && options.groups.length === 0 && !options.changed) {
        return { scenarios, groups: ["all"], notes };
    }

    return {
        scenarios: scenarios.filter((scenario) => selected.has(scenario.name)),
        groups: groupNames.filter((name) => used.has(name)),
        notes
    };
};

const printPlan = (selection) => {
    for (const note of selection.notes) console.log(note);
    if (selection.empty) return;
    console.log(`Группы: ${selection.groups.length > 0 ? selection.groups.join(", ") : "(без группы)"}`);
    console.log(`Сценарии (${selection.scenarios.length}): ${selection.scenarios.map((scenario) => scenario.name).join(", ") || "(нет)"}`);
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
        email: count(join(logsDir, "email_stub.log")),
        telegram: count(join(logsDir, "telegram_stub.log"))
    };
};

const assertPortsFree = async () => {
    const busy = [];
    const names = {
        [ports.mainHttp]: "main", [ports.gameHttp]: "game", [ports.captchaStub]: "captcha-stub",
        [ports.emailStub]: "email-stub", [ports.telegramStub]: "telegram-stub"
    };
    for (const port of Object.keys(names)) {
        if (await tcpProbe(Number(port))) busy.push(`${names[port]}:${port}`);
    }
    if (busy.length > 0) {
        throw new Error(`Порты тестового стенда уже заняты (${busy.join(", ")}). Вероятно, работает другой прогон tests/ или не завершён предыдущий. Остановите его и повторите.`);
    }
};

const main = async () => {
    const options = parseArgs();
    if (options.error) {
        console.error(options.error);
        return 2;
    }

    const scenarios = discoverScenarios();
    const problems = validateGroups(scenarios);
    if (problems.length > 0) {
        console.error(`tests/groups.js расходится со сценариями:\n  ${problems.join("\n  ")}`);
        return 2;
    }

    if (options.groupsList) {
        printGroups(scenarios);
        return 0;
    }

    if (options.list) {
        console.log("Сценарии:");
        for (const scenario of scenarios) console.log(`  ${scenario.name}`);
        if (scenarios.length === 0) console.log("  (пока нет сценариев в tests/scenarios)");
        console.log("\nГруппы: node tests/run.js --groups");
        return 0;
    }

    const selection = resolveSelection(options, scenarios);
    if (selection.error) {
        console.error(selection.error);
        return 2;
    }
    if (options.plan) {
        printPlan(selection);
        return 0;
    }
    if (selection.empty) {
        for (const note of selection.notes) console.log(note);
        return 0;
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
        for (const note of selection.notes) console.log(note);
        if (selection.groups.length > 0) console.log(`Группы прогона: ${selection.groups.join(", ")}`);

        console.log(`[1/6] Синтаксис: node --check по tests/...`);
        syntaxFiles = syntaxCheck();
        console.log(`      OK: ${syntaxFiles} файлов`);

        await assertPortsFree();

        console.log("[2/6] Подготовка tmp и генерация .env...");
        prepareTmp();
        writeTestEnvs();

        console.log(`[3/6] Контейнеры БД (postgres:${ports.postgres}, redis:${ports.redis})...`);
        await startDb();

        console.log(`[4/6] Стабы captcha:${ports.captchaStub} email:${ports.emailStub} telegram:${ports.telegramStub}...`);
        await startStubs(ports.captchaStub, ports.emailStub, ports.telegramStub);

        console.log(`[5/6] Сервисы main:${ports.mainHttp} game:${ports.gameHttp}...`);
        services.push(startService("main", serviceDir("main"), ports.mainHttp, serviceLog("main")));
        await waitHttp(`${mainBaseUrl}/server/all`, 45000, "main");
        services.push(startService("game", serviceDir("game"), ports.gameHttp, serviceLog("game")));
        await waitHttp(`${gameBaseUrl}/game/online`, 45000, "game");

        if (selection.scenarios.length === 0) {
            console.log("[6/6] Сценариев нет — стенд поднят и проверен, teardown...");
        } else {
            console.log(`[6/6] Прогон сценариев (${selection.scenarios.length}, строго последовательно)...`);
        }

        const results = [];
        let stopped = false;
        for (const scenario of selection.scenarios) {
            const result = runScenario(scenario);
            results.push(result);
            if (!result.ok && options.failFast) {
                stopped = true;
                break;
            }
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
        console.log(`\nИтого: ${results.length - failedCount}/${results.length} прошло. Стабы: captcha=${usage.captcha}, email=${usage.email}, telegram=${usage.telegram}`);
        if (stopped) {
            console.log(`--fail-fast: прогон остановлен на первом FAIL, не запущено сценариев: ${selection.scenarios.length - results.length}`);
        }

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