// tests/scenarios/email.test.js
import { test } from "node:test";
import { readFileSync, existsSync } from "node:fs";
import { createMainClient, registerUser, loginUser, captchaHeaders } from "../lib/fixtures.js";
import { assertStatus, assertCode, assertOk, assertEqual } from "../lib/assert.js";
import { logsDir } from "../infra/env.js";
import { join } from "node:path";

test("email: привязка почты без авторизации", async () => {
    const client = createMainClient();
    const response = await client.post("/user/email/bind", { email: "user@example.com" });
    assertStatus(response, 401, "привязка без токена");
    assertCode(response, "common.not_authorized", "привязка без токена");
});

test("email: привязка с некорректной почтой", async () => {
    const mainClient = createMainClient();
    const credentials = await registerUser(mainClient);
    const token = await loginUser(mainClient, credentials);
    const response = await mainClient.post("/user/email/bind", { email: "not-an-email" }, { headers: { ...mainClient.bearer(token), ...captchaHeaders() } });
    assertOk(response.status >= 400, "некорректная почта отклонена");
    assertOk(typeof (response.body && response.body.code) === "string", "получен код ошибки i18n");
});

test("email: запрос кода привязки отправляет письмо через стаб", async () => {
    const mainClient = createMainClient();
    const credentials = await registerUser(mainClient);
    const token = await loginUser(mainClient, credentials);
    const response = await mainClient.post("/user/email/bind", { email: "integration-test@example.com" }, { headers: { ...mainClient.bearer(token), ...captchaHeaders() } });
    assertStatus(response, 200, "запрос кода привязки");
    assertCode(response, "email.code_sent", "запрос кода привязки");
    assertEqual(typeof response.body.email, "string", "маскированный email в ответе");
    const stubLog = join(logsDir, "email_stub.log");
    assertOk(existsSync(stubLog), "стаб email получил запрос от main");
    const logContent = existsSync(stubLog) ? readFileSync(stubLog, "utf8") : "";
    assertOk(logContent.includes("integration-test@example.com"), "в логе стаба есть адрес получателя");
});

test("email: подтверждение привязки неверным кодом", async () => {
    const mainClient = createMainClient();
    const credentials = await registerUser(mainClient);
    const token = await loginUser(mainClient, credentials);
    await mainClient.post("/user/email/bind", { email: "confirm-test@example.com" }, { headers: { ...mainClient.bearer(token), ...captchaHeaders() } });
    const response = await mainClient.post("/user/email/bind/confirm", { code: "000000" }, { headers: { ...mainClient.bearer(token), ...captchaHeaders() } });
    assertOk(response.status >= 400, "неверный код отклонён");
    assertOk(typeof (response.body && response.body.code) === "string", "получен код ошибки i18n");
});

test("email: подтверждение без кода", async () => {
    const mainClient = createMainClient();
    const credentials = await registerUser(mainClient);
    const token = await loginUser(mainClient, credentials);
    const response = await mainClient.post("/user/email/bind/confirm", {}, { headers: { ...mainClient.bearer(token), ...captchaHeaders() } });
    assertStatus(response, 400, "подтверждение без кода");
    assertCode(response, "email.code_required", "подтверждение без кода");
});

test("email: выход из сессии", async () => {
    const mainClient = createMainClient();
    const credentials = await registerUser(mainClient);
    const token = await loginUser(mainClient, credentials);
    const logout = await mainClient.post("/user/logout", {}, { headers: mainClient.bearer(token) });
    assertOk(logout.status < 500, `logout прошёл без ошибки сервера: ${logout.status}`);
    const profile = await mainClient.get("/user/profile", { headers: mainClient.bearer(token) });
    assertStatus(profile, 401, "профиль после logout");
    assertCode(profile, "common.not_authorized", "профиль после logout");
});