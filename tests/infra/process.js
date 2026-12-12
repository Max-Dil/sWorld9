// tests/infra/process.js
import { spawn, spawnSync } from "node:child_process";
import { createWriteStream } from "node:fs";
import { join } from "node:path";
import { repoRoot, tcpProbe, wslPath, runningInsideWsl } from "./env.js";

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

export function serviceDir(service) {
    return join(repoRoot, service);
}

export function serviceLog(service) {
    return join(repoRoot, "tests", "tmp", "logs", `${service}.log`);
}

export function serviceLuaLogs(service) {
    return ["error.log", "warning.log", "info.log"].map((file) => join(repoRoot, service, "logs", file));
}

export async function waitHttp(url, timeoutMs, label) {
    const deadline = Date.now() + timeoutMs;
    while (Date.now() < deadline) {
        try {
            const response = await fetch(url, { signal: AbortSignal.timeout(2000) });
            if (response.status < 600) return;
        } catch {}
        await sleep(400);
    }
    throw new Error(`${label} не ответил на ${url} за ${timeoutMs / 1000} с. Смотри логи в tests/tmp/logs/`);
}

export async function waitPortClosed(port, timeoutMs) {
    const deadline = Date.now() + timeoutMs;
    while (Date.now() < deadline) {
        if (!(await tcpProbe(port))) return true;
        await sleep(300);
    }
    return false;
}

export function startService(name, dir, port, logFile) {
    const logStream = createWriteStream(logFile, { flags: "a" });
    const dirPosix = wslPath(dir);
    const launchCommand = `cd "${dirPosix}" && exec ./lunet main.lua`;
    const child = runningInsideWsl
        ? spawn("bash", ["-c", launchCommand], { stdio: ["ignore", "pipe", "pipe"] })
        : spawn("wsl.exe", ["bash", "-c", launchCommand], { stdio: ["ignore", "pipe", "pipe"], windowsHide: true });
    child.stdout.pipe(logStream, { end: false });
    child.stderr.pipe(logStream, { end: false });
    const service = { name, port, child, logStream, exitInfo: null };
    child.on("exit", (code, signal) => {
        service.exitInfo = code === null ? `signal ${signal}` : `exit ${code}`;
    });
    child.on("close", () => {
        if (!logStream.writableEnded) logStream.end();
    });
    return service;
}

const runKillByPort = (port) => {
    const command =
        `P=$(fuser ${port}/tcp 2>/dev/null | tr -d ' '); ` +
        `if [ -n "$P" ]; then kill -TERM $P 2>/dev/null; fi; ` +
        `sleep 1; ` +
        `P=$(fuser ${port}/tcp 2>/dev/null | tr -d ' '); ` +
        `if [ -n "$P" ]; then kill -KILL $P 2>/dev/null; fi; ` +
        `true`;
    if (runningInsideWsl) {
        spawnSync("bash", ["-c", command], { stdio: "ignore" });
    } else {
        spawnSync("wsl.exe", ["bash", "-c", command], { stdio: "ignore", windowsHide: true });
    }
};

export async function stopService(service) {
    if (!service) return;
    if (runningInsideWsl) {
        try {
            service.child.kill("SIGTERM");
        } catch {}
    } else {
        try {
            spawnSync("taskkill", ["/pid", String(service.child.pid), "/T", "/F"], { stdio: "ignore" });
        } catch {}
    }
    let closed = await waitPortClosed(service.port, 8000);
    if (!closed) {
        runKillByPort(service.port);
        closed = await waitPortClosed(service.port, 4000);
    }
    if (!closed) {
        throw new Error(`Не удалось остановить сервис ${service.name} (порт ${service.port} занят)`);
    }
}