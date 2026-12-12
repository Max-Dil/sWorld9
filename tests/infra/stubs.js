// tests/infra/stubs.js
import { spawn, spawnSync } from "node:child_process";
import { join } from "node:path";
import { logsDir, wslPath, tcpProbe, runningInsideWsl } from "./env.js";

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

export const stubStats = { captchaValidated: 0, emailsSent: 0 };

let worker = null;
let captchaPort = 0;
let emailPort = 0;
let telegramPort = 0;

export async function startStubs(captcha, email, telegram) {
    captchaPort = captcha;
    emailPort = email;
    telegramPort = telegram;
    const workerFile = wslPath(join(import.meta.dirname, "stubs_worker.js"));
    const spawnArgs = ["node", workerFile, String(captcha), String(email), String(telegram), wslPath(logsDir)];
    worker = runningInsideWsl
        ? spawn("node", spawnArgs.slice(1), { stdio: ["ignore", "ignore", "pipe"] })
        : spawn("wsl.exe", spawnArgs, { stdio: ["ignore", "ignore", "pipe"], windowsHide: true });
    let stderr = "";
    worker.stderr.on("data", (chunk) => {
        stderr += chunk.toString();
    });
    const deadline = Date.now() + 15000;
    let captchaUp = false;
    let emailUp = false;
    let telegramUp = false;
    while (Date.now() < deadline) {
        captchaUp = captchaUp || await tcpProbe(captcha);
        emailUp = emailUp || await tcpProbe(email);
        telegramUp = telegramUp || await tcpProbe(telegram);
        if (captchaUp && emailUp && telegramUp) return;
        await sleep(200);
    }
    throw new Error(
        `Стабы не поднялись за 15 с (captcha:${captchaUp ? "ok" : "нет"}, email:${emailUp ? "ok" : "нет"}, telegram:${telegramUp ? "ok" : "нет"}). ${stderr}`
    );
}

export function stopStubs() {
    if (!worker) return;
    if (runningInsideWsl) {
        try {
            worker.kill("SIGKILL");
        } catch {}
    } else {
        try {
            spawnSync("taskkill", ["/pid", String(worker.pid), "/T", "/F"], { stdio: "ignore" });
        } catch {}
    }
    worker = null;
    const command =
        `for p in ${captchaPort} ${emailPort} ${telegramPort}; do ` +
        `P=$(fuser $p/tcp 2>/dev/null | tr -d ' '); ` +
        `if [ -n "$P" ]; then kill -KILL $P 2>/dev/null; fi; done; true`;
    if (runningInsideWsl) {
        spawnSync("bash", ["-c", command], { stdio: "ignore" });
    } else {
        spawnSync("wsl.exe", ["bash", "-c", command], { stdio: "ignore", windowsHide: true });
    }
}