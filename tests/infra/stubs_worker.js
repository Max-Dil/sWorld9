// tests/infra/stubs_worker.js
import http from "node:http";
import { appendFileSync } from "node:fs";

const captchaPort = Number(process.argv[2]);
const emailPort = Number(process.argv[3]);
const telegramPort = Number(process.argv[4]);
const logsDir = process.argv[5];

const readBody = (req) =>
    new Promise((resolve) => {
        let body = "";
        req.on("data", (chunk) => {
            body += chunk;
        });
        req.on("end", () => resolve(body));
        req.on("error", () => resolve(""));
    });

const startServer = (port, name, logFile, handler) =>
    new Promise((resolve, reject) => {
        const server = http.createServer((req, res) => {
            void readBody(req).then((body) => handler(req, res, body, logFile));
        });
        server.on("error", (err) => reject(new Error(`${name}: ${err.message}`)));
        server.listen(port, "127.0.0.1", () => resolve(server));
    });

const captchaServer = await startServer(captchaPort, "captcha", `${logsDir}/captcha_stub.log`, (req, res, body, logFile) => {
    appendFileSync(logFile, `${new Date().toISOString()} ${req.method} ${req.url} ${body}\n`);
    if (req.url === "/api/captcha/validate" || req.url === "/api/captcha/invalidate") {
        res.writeHead(200, { "Content-Type": "application/json" });
        res.end(JSON.stringify({ success: true }));
        return;
    }
    res.writeHead(404, { "Content-Type": "application/json" });
    res.end(JSON.stringify({ error: "not_found" }));
});

const emailServer = await startServer(emailPort, "email", `${logsDir}/email_stub.log`, (req, res, body, logFile) => {
    appendFileSync(logFile, `${new Date().toISOString()} ${req.method} ${req.url} ${body}\n`);
    if (req.url === "/api/send") {
        res.writeHead(200, { "Content-Type": "application/json" });
        res.end(JSON.stringify({ ok: true }));
        return;
    }
    res.writeHead(404, { "Content-Type": "application/json" });
    res.end(JSON.stringify({ error: "not_found" }));
});

const telegramServer = await startServer(telegramPort, "telegram", `${logsDir}/telegram_stub.log`, (req, res, body, logFile) => {
    appendFileSync(logFile, `${new Date().toISOString()} ${req.method} ${req.url} ${body}\n`);
    if (req.url === "/api/send") {
        res.writeHead(200, { "Content-Type": "application/json" });
        res.end(JSON.stringify({ status: "queued" }));
        return;
    }
    if (req.url === "/health") {
        res.writeHead(200, { "Content-Type": "application/json" });
        res.end(JSON.stringify({ status: "healthy" }));
        return;
    }
    res.writeHead(404, { "Content-Type": "application/json" });
    res.end(JSON.stringify({ error: "not_found" }));
});

process.on("SIGTERM", () => {
    captchaServer.close();
    emailServer.close();
    telegramServer.close();
    process.exit(0);
});

setInterval(() => {}, 3600000);