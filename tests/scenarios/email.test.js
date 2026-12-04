// tests/scenarios/email.test.js
import { test } from "node:test";
import { createMainClient, registerUser, loginUser, createGuest, captchaHeaders, uniqueEmail, bindEmail, requestBindCode, fetchRaw, findStubEmail } from "../lib/fixtures.js";
import { assertStatus, assertCode, assertEqual, assertOk } from "../lib/assert.js";
import { mainBaseUrl } from "../infra/env.js";

const authed = (client, token) => ({ headers: { ...client.bearer(token), ...captchaHeaders() } });
const bind = (client, token, email) => client.post("/user/email/bind", { email }, authed(client, token));
const confirm = (client, token, code) => client.post("/user/email/bind/confirm", { code }, authed(client, token));

test("email: привязка почты без авторизации", async () => {
    const client = createMainClient();
    const request = await client.post("/user/email/bind", { email: uniqueEmail() }, { headers: captchaHeaders() });
    assertStatus(request, 401, "запрос кода без токена");
    assertCode(request, "common.not_authorized", "запрос кода без токена");
    const confirmed = await client.post("/user/email/bind/confirm", { code: "123456" });
    assertStatus(confirmed, 401, "подтверждение без токена");
    assertCode(confirmed, "common.not_authorized", "подтверждение без токена");
    const stored = await client.get("/user/email");
    assertStatus(stored, 401, "получение почты без токена");
    assertCode(stored, "common.not_authorized", "получение почты без токена");
});

test("email: гостевой аккаунт не может работать с почтой", async () => {
    const client = createMainClient();
    const token = await createGuest(client);
    const request = await bind(client, token, uniqueEmail());
    assertStatus(request, 403, "запрос кода гостем");
    assertCode(request, "user.guest_forbidden", "запрос кода гостем");
    const confirmed = await confirm(client, token, "123456");
    assertStatus(confirmed, 403, "подтверждение гостем");
    assertCode(confirmed, "user.guest_forbidden", "подтверждение гостем");
    const stored = await client.get("/user/email", { headers: client.bearer(token) });
    assertStatus(stored, 403, "получение почты гостем");
    assertCode(stored, "user.guest_forbidden", "получение почты гостем");
});

test("email: валидация почты при запросе привязки", async () => {
    const client = createMainClient();
    const token = await loginUser(client, await registerUser(client));
    const cases = [
        ["not-an-email", "user.email_invalid"],
        [123, "user.email_required"],
        ["", "user.email_required"],
        [`${"a".repeat(250)}@example.com`, "user.email_too_long"],
        [`${"a".repeat(65)}@example.com`, "user.email_invalid"],
        ["a@example", "user.email_invalid"],
        ["a@example.c", "user.email_invalid"],
        ["@example.com", "user.email_invalid"],
        [".abc@example.com", "user.email_invalid"],
        ["a..b@example.com", "user.email_invalid"],
        ["a@example..com", "user.email_invalid"],
        ["a b@example.com", "user.email_invalid"]
    ];
    for (const [email, code] of cases) {
        const response = await bind(client, token, email);
        assertStatus(response, 400, `почта ${JSON.stringify(String(email).slice(0, 40))}`);
        assertCode(response, code, `почта ${JSON.stringify(String(email).slice(0, 40))}`);
    }
    const noEmail = await client.post("/user/email/bind", {}, authed(client, token));
    assertStatus(noEmail, 400, "запрос без поля email");
    assertCode(noEmail, "user.email_required", "запрос без поля email");
    const noBody = await client.post("/user/email/bind", undefined, authed(client, token));
    assertStatus(noBody, 400, "запрос без тела");
    assertCode(noBody, "common.empty_body", "запрос без тела");
    const broken = await fetchRaw(mainBaseUrl, "POST", "/user/email/bind", "{\"email\":", authed(client, token).headers);
    assertStatus(broken, 400, "запрос с битым JSON");
    assertCode(broken, "common.empty_body", "запрос с битым JSON");
});

test("email: запрос кода привязки без капчи", async () => {
    const client = createMainClient();
    const token = await loginUser(client, await registerUser(client));
    const response = await client.post("/user/email/bind", { email: uniqueEmail() }, { headers: client.bearer(token) });
    assertStatus(response, 403, "запрос кода без капчи");
    assertCode(response, "captcha.required", "запрос кода без капчи");
});

test("email: запрос кода привязки отправляет письмо через стаб", async () => {
    const client = createMainClient();
    const token = await loginUser(client, await registerUser(client));
    const email = "integration-test@example.com";
    const response = await bind(client, token, email);
    assertStatus(response, 200, "запрос кода привязки");
    assertCode(response, "email.code_sent", "запрос кода привязки");
    assertEqual(response.body.ok, true, "запрос кода привязки вернул ok");
    assertEqual(response.body.email, "i***@example.com", "маскированный email в ответе");
    const mail = findStubEmail((item) => item.recipient_email === email && item.subject === "Привязка почты sWorld");
    assertOk(mail !== null, "стаб email получил запрос от main");
    assertOk(/Код подтверждения привязки почты: \d{6}/.test(mail.message), "текст письма содержит шестизначный код");
});

test("email: код привязки отправляется на почту в нижнем регистре", async () => {
    const client = createMainClient();
    const token = await loginUser(client, await registerUser(client));
    const email = uniqueEmail();
    const response = await bind(client, token, email.toUpperCase());
    assertStatus(response, 200, "запрос кода для почты в верхнем регистре");
    assertEqual(response.body.email, `${email[0].toUpperCase()}***@EXAMPLE.COM`, "маска строится по присланному адресу");
    const mail = findStubEmail((item) => item.recipient_email === email && item.subject === "Привязка почты sWorld");
    assertOk(mail !== null, "письмо отправлено на адрес в нижнем регистре");
});

test("email: подтверждение без кода", async () => {
    const client = createMainClient();
    const token = await loginUser(client, await registerUser(client));
    const response = await client.post("/user/email/bind/confirm", {}, authed(client, token));
    assertStatus(response, 400, "подтверждение без кода");
    assertCode(response, "email.code_required", "подтверждение без кода");
    const noBody = await client.post("/user/email/bind/confirm", undefined, authed(client, token));
    assertStatus(noBody, 400, "подтверждение без тела");
    assertCode(noBody, "common.empty_body", "подтверждение без тела");
});

test("email: подтверждение без предварительного запроса кода", async () => {
    const client = createMainClient();
    const token = await loginUser(client, await registerUser(client));
    const response = await confirm(client, token, "123456");
    assertStatus(response, 400, "подтверждение без запроса кода");
    assertCode(response, "email.code_expired", "подтверждение без запроса кода");
});

test("email: подтверждение привязки неверным кодом", async () => {
    const client = createMainClient();
    const token = await loginUser(client, await registerUser(client));
    const email = uniqueEmail();
    const code = await requestBindCode(client, token, email);
    const wrong = code === "000000" ? "000001" : "000000";
    for (const [value, label] of [[wrong, "неверный код"], ["abcdef", "код из букв"], ["1234567", "длинный код"], ["12 34", "короткий код"]]) {
        const response = await confirm(client, token, value);
        assertStatus(response, 400, `подтверждение: ${label}`);
        assertCode(response, "email.code_invalid", `подтверждение: ${label}`);
    }
});

test("email: успешная привязка почты", async () => {
    const client = createMainClient();
    const token = await loginUser(client, await registerUser(client));
    const empty = await client.get("/user/email", { headers: client.bearer(token) });
    assertStatus(empty, 200, "почта до привязки");
    assertEqual(empty.body.email, "", "до привязки почта пустая");
    const email = uniqueEmail();
    const bound = await bindEmail(client, token, email);
    assertCode(bound.confirmed, "email.bound", "подтверждение привязки");
    assertEqual(bound.confirmed.body.ok, true, "подтверждение привязки вернуло ok");
    assertEqual(bound.confirmed.body.email, `${email[0]}***@example.com`, "маскированная почта в ответе");
    const stored = await client.get("/user/email", { headers: client.bearer(token) });
    assertStatus(stored, 200, "почта после привязки");
    assertEqual(stored.body.email, email, "привязанная почта");
    const profile = await client.get("/user/profile", { headers: client.bearer(token) });
    assertEqual(profile.body.email, `${email[0]}***@example.com`, "почта в профиле замаскирована");
});

test("email: почта уже привязана к другому аккаунту", async () => {
    const client = createMainClient();
    const email = uniqueEmail();
    const firstToken = await loginUser(client, await registerUser(client));
    await bindEmail(client, firstToken, email);
    const secondToken = await loginUser(client, await registerUser(client));
    const secondCode = await requestBindCode(client, secondToken, email);
    const taken = await confirm(client, secondToken, secondCode);
    assertStatus(taken, 409, "повторная привязка почты");
    assertCode(taken, "user.email_taken", "повторная привязка почты");
    const second = await client.get("/user/email", { headers: client.bearer(secondToken) });
    assertEqual(second.body.email, "", "почта второго аккаунта осталась пустой");
    const otherCase = await loginUser(client, await registerUser(client));
    const otherCaseCode = await requestBindCode(client, otherCase, email.toUpperCase());
    const caseTaken = await confirm(client, otherCase, otherCaseCode);
    assertStatus(caseTaken, 409, "повторная привязка почты в другом регистре");
    assertCode(caseTaken, "user.email_taken", "повторная привязка почты в другом регистре");
});

test("email: повторная привязка новой почты тому же аккаунту", async () => {
    const client = createMainClient();
    const token = await loginUser(client, await registerUser(client));
    const first = uniqueEmail();
    await bindEmail(client, token, first);
    const second = uniqueEmail();
    await bindEmail(client, token, second);
    const stored = await client.get("/user/email", { headers: client.bearer(token) });
    assertEqual(stored.body.email, second, "почта заменена");
    const freed = await loginUser(client, await registerUser(client));
    const freedCode = await requestBindCode(client, freed, first);
    const released = await confirm(client, freed, freedCode);
    assertStatus(released, 200, "освободившуюся почту можно привязать к другому аккаунту");
    assertCode(released, "email.bound", "освободившуюся почту можно привязать к другому аккаунту");
});

test("email: лимит запросов кода привязки", async () => {
    const client = createMainClient();
    const token = await loginUser(client, await registerUser(client));
    for (let attempt = 1; attempt <= 3; attempt += 1) {
        const response = await bind(client, token, uniqueEmail());
        assertStatus(response, 200, `запрос кода №${attempt}`);
        assertCode(response, "email.code_sent", `запрос кода №${attempt}`);
    }
    const fourth = await bind(client, token, uniqueEmail());
    assertStatus(fourth, 429, "четвёртый запрос кода за час");
    assertCode(fourth, "email.bind_limit", "четвёртый запрос кода за час");
    const invalid = await bind(client, token, "not-an-email");
    assertCode(invalid, "user.email_invalid", "валидация почты выполняется до лимита");
});

test("email: лимит попыток ввода кода привязки", async () => {
    const client = createMainClient();
    const token = await loginUser(client, await registerUser(client));
    const email = uniqueEmail();
    const code = await requestBindCode(client, token, email);
    const wrong = code === "000000" ? "000001" : "000000";
    for (let attempt = 1; attempt <= 5; attempt += 1) {
        const response = await confirm(client, token, wrong);
        assertStatus(response, 400, `попытка №${attempt}`);
        assertCode(response, "email.code_invalid", `попытка №${attempt}`);
    }
    const sixth = await confirm(client, token, wrong);
    assertStatus(sixth, 429, "шестая попытка ввода кода");
    assertCode(sixth, "email.too_many_attempts", "шестая попытка ввода кода");
    const rightCode = await confirm(client, token, code);
    assertStatus(rightCode, 400, "верный код после исчерпания попыток");
    assertCode(rightCode, "email.code_expired", "верный код после исчерпания попыток");
    const stored = await client.get("/user/email", { headers: client.bearer(token) });
    assertEqual(stored.body.email, "", "почта не привязана после исчерпания попыток");
});