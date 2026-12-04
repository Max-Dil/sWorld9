// tests/infra/cleanup.js
import { appendFileSync } from "node:fs";
import { join } from "node:path";
import { logsDir } from "./env.js";

const steps = [];
let running = false;
let done = false;

export function registerCleanup(fn, label) {
    steps.push({ fn, label });
}

export async function runCleanup(reason) {
    if (running || done) return;
    running = true;
    const cleanupLog = join(logsDir, "cleanup.log");
    appendFileSync(cleanupLog, `${new Date().toISOString()} cleanup start (${reason})\n`);
    for (const step of steps.reverse()) {
        try {
            await step.fn();
            appendFileSync(cleanupLog, `${new Date().toISOString()} cleanup ok: ${step.label}\n`);
        } catch (err) {
            appendFileSync(cleanupLog, `${new Date().toISOString()} cleanup fail: ${step.label}: ${err.message}\n`);
            console.error(`cleanup: ${step.label}: ${err.message}`);
        }
    }
    done = true;
}

export function installSignalHandlers() {
    const handler = (signal) => {
        void runCleanup(signal).then(() => process.exit(130));
    };
    process.on("SIGINT", () => handler("SIGINT"));
    process.on("SIGTERM", () => handler("SIGTERM"));
}