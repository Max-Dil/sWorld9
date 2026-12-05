// tests/scenarios/auth.test.js
import { test } from "node:test";
import { createMainClient, registerUser, loginUser, createGuest, captchaHeaders, uniqueName, uniqueIp, uniqueEmail, setMainAdminFlag, bindEmail, requestPasswordReset, fetchRaw, findStubEmail, extractCode } from "../lib/fixtures.js";
import { assertStatus, assertCode, assertEqual, assertOk, assertHasField } from "../lib/assert.js";
import { mainBaseUrl, ports, secrets } from "../infra/env.js";

const PASSWORD = "Password12345";
const AGE_CONFIRMED = true;
const captcha = { headers: captchaHeaders() };
const withIp = (ip, headers = {}) => ({ "x-real-ip": ip, ...captchaHeaders(), ...headers });

test("auth: регистрация нового пользователя", async () => {
    const client = createMainClient();
    const response = await client.post("/auth/register", { age_confirmed: AGE_CONFIRMED, captcha_telemetry: true, username: uniqueName("authreg"), password: PASSWORD }, captcha);
    assertStatus(response, 200, "регистрация");
    assertEqual(response.body.ok, true, "регистрация вернула ok");
    assertEqual(client.cookie, null, "регистрация не устанавливает cookie сессии");
});

test("auth: регистрация обрезает пробелы вокруг никнейма", async () => {
    const client = createMainClient();
    const username = uniqueName("authtrim");
    const response = await client.post("/auth/register", { age_confirmed: AGE_CONFIRMED, captcha_telemetry: true, username: `  ${username}  `, password: PASSWORD }, captcha);
    assertStatus(response, 200, "регистрация с пробелами вокруг никнейма");
    const login = await client.post("/auth/login", { identifier: `  ${username}  `, password: PASSWORD }, captcha);
    assertStatus(login, 200, "вход с пробелами вокруг логина");
});

test("auth: повторная регистрация занятого никнейма", async () => {
    const client = createMainClient();
    const username = uniqueName("authdup");
    const first = await client.post("/auth/register", { age_confirmed: AGE_CONFIRMED, captcha_telemetry: true, username, password: PASSWORD }, captcha);
    assertStatus(first, 200, "первая регистрация");
    const second = await client.post("/auth/register", { age_confirmed: AGE_CONFIRMED, captcha_telemetry: true, username, password: PASSWORD }, captcha);
    assertStatus(second, 409, "повторная регистрация");
    assertCode(second, "user.nickname_taken", "повторная регистрация");
});

test("auth: валидация никнейма и пароля при регистрации", async () => {
    const client = createMainClient();
    const cases = [
        ["ab", PASSWORD, "user.nickname_length"],
        ["a".repeat(21), PASSWORD, "user.nickname_length"],
        ["sombot.bot", PASSWORD, "user.nickname_bot_suffix"],
        ["bad name!", PASSWORD, "user.nickname_format"],
        [123, PASSWORD, "user.nickname_not_string"],
        [uniqueName("authpass"), "short", "user.password_min_length"],
        [uniqueName("authlong"), "p".repeat(51), "user.password_max_length"],
        [uniqueName("authnotstr"), 12345678, "user.password_not_string"]
    ];
    for (const [username, password, code] of cases) {
        const response = await client.post("/auth/register", { age_confirmed: AGE_CONFIRMED, captcha_telemetry: true, username, password }, captcha);
        assertStatus(response, 400, `регистрация ${JSON.stringify(username)}`);
        assertCode(response, code, `регистрация ${JSON.stringify(username)}`);
    }
});

test("auth: регистрация с пустым, битым и не объектным телом", async () => {
    const client = createMainClient();
    const noBody = await client.post("/auth/register", undefined, captcha);
    assertStatus(noBody, 400, "регистрация без тела");
    assertCode(noBody, "common.empty_body", "регистрация без тела");
    const broken = await fetchRaw(mainBaseUrl, "POST", "/auth/register", "{bad", captchaHeaders());
    assertStatus(broken, 400, "регистрация с битым JSON");
    assertCode(broken, "common.empty_body", "регистрация с битым JSON");
    const scalar = await fetchRaw(mainBaseUrl, "POST", "/auth/register", "123", captchaHeaders());
    assertStatus(scalar, 400, "регистрация с числом вместо объекта");
    assertCode(scalar, "common.empty_body", "регистрация с числом вместо объекта");
    const array = await client.post("/auth/register", [], captcha);
    assertStatus(array, 400, "регистрация с массивом");
    assertCode(array, "user.nickname_not_string", "регистрация с массивом");
});

test("auth: регистрация без капчи", async () => {
    const client = createMainClient();
    const response = await client.post("/auth/register", { age_confirmed: AGE_CONFIRMED, captcha_telemetry: true, username: uniqueName("authcap"), password: PASSWORD });
    assertStatus(response, 403, "регистрация без капчи");
    assertCode(response, "captcha.required", "регистрация без капчи");
});

test("auth: запрос от не-браузерного клиента", async () => {
    const client = createMainClient();
    const curl = await client.post("/auth/register", { age_confirmed: AGE_CONFIRMED, captcha_telemetry: true, username: uniqueName("authbot"), password: PASSWORD }, { headers: { "user-agent": "curl/8.0.1" } });
    assertStatus(curl, 403, "заблокированный user-agent");
    assertCode(curl, "common.browser_only", "заблокированный user-agent");
    const noMozilla = await client.post("/auth/register", { age_confirmed: AGE_CONFIRMED, captcha_telemetry: true, username: uniqueName("authbot"), password: PASSWORD }, { headers: { "user-agent": "sWorldIntegrationTests/1.0" } });
    assertStatus(noMozilla, 403, "user-agent без Mozilla");
    assertCode(noMozilla, "common.browser_only", "user-agent без Mozilla");
    const shortAgent = await client.post("/auth/register", { age_confirmed: AGE_CONFIRMED, captcha_telemetry: true, username: uniqueName("authbot"), password: PASSWORD }, { headers: { "user-agent": "Mozilla/5.0" } });
    assertStatus(shortAgent, 403, "слишком короткий user-agent");
    assertCode(shortAgent, "common.browser_only", "слишком короткий user-agent");
    const noAccept = await client.post("/auth/register", { age_confirmed: AGE_CONFIRMED, captcha_telemetry: true, username: uniqueName("authbot"), password: PASSWORD }, { headers: { accept: "" } });
    assertStatus(noAccept, 403, "запрос без заголовка accept");
    assertCode(noAccept, "common.browser_only", "запрос без заголовка accept");
});

test("auth: успешный вход", async () => {
    const client = createMainClient();
    const credentials = { username: uniqueName("authlogin"), password: PASSWORD };
    await registerUser(client, credentials);
    const response = await client.post("/auth/login", { identifier: credentials.username, password: credentials.password }, captcha);
    assertStatus(response, 200, "вход");
    assertEqual(response.body.token.length, 43, "длина токена");
    assertCode(response, "auth.welcome", "вход");
    assertEqual(client.cookie, `auth_token=${response.body.token}`, "cookie auth_token после входа");
});

test("auth: вход с неверным паролем", async () => {
    const client = createMainClient();
    const credentials = { username: uniqueName("authwrong"), password: PASSWORD };
    await registerUser(client, credentials);
    const response = await client.post("/auth/login", { identifier: credentials.username, password: "WrongPassword999" }, captcha);
    assertStatus(response, 401, "неверный пароль");
    assertCode(response, "auth.invalid_login", "неверный пароль");
    assertEqual(client.cookie, null, "cookie не устанавливается при неверном пароле");
});

test("auth: вход несуществующего пользователя", async () => {
    const client = createMainClient();
    const response = await client.post("/auth/login", { identifier: uniqueName("nobody"), password: PASSWORD }, captcha);
    assertStatus(response, 401, "несуществующий пользователь");
    assertCode(response, "auth.invalid_login", "несуществующий пользователь");
});

test("auth: вход без логина и пароля", async () => {
    const client = createMainClient();
    const username = uniqueName("authempty");
    const cases = [
        [{}, "вход с пустым объектом"],
        [{ identifier: username }, "вход без пароля"],
        [{ password: PASSWORD }, "вход без логина"],
        [{ identifier: username, password: 12345678 }, "вход с паролем не строкой"],
        [{ identifier: 123, password: PASSWORD }, "вход с логином не строкой"],
        [[], "вход с массивом"]
    ];
    for (const [body, label] of cases) {
        const response = await client.post("/auth/login", body, captcha);
        assertStatus(response, 400, label);
        assertCode(response, "auth.login_password_required", label);
    }
    const noBody = await client.post("/auth/login", undefined, captcha);
    assertStatus(noBody, 400, "вход без тела");
    assertCode(noBody, "auth.login_password_required", "вход без тела");
    const broken = await fetchRaw(mainBaseUrl, "POST", "/auth/login", "{\"identifier\":", captchaHeaders());
    assertStatus(broken, 400, "вход с битым JSON");
    assertCode(broken, "auth.login_password_required", "вход с битым JSON");
});

test("auth: повторный вход заменяет сессию", async () => {
    const client = createMainClient();
    const credentials = await registerUser(client);
    const first = await loginUser(client, credentials);
    const second = await loginUser(client, credentials);
    assertOk(first !== second, "повторный вход выдаёт новый токен");
    const oldSession = await client.get("/user/profile", { headers: client.bearer(first) });
    assertStatus(oldSession, 401, "старая сессия после повторного входа");
    assertCode(oldSession, "common.not_authorized", "старая сессия после повторного входа");
    const newSession = await client.get("/user/profile", { headers: client.bearer(second) });
    assertStatus(newSession, 200, "новая сессия после повторного входа");
});

test("auth: гостевая сессия", async () => {
    const client = createMainClient();
    const response = await client.post("/auth/guest", { age_confirmed: AGE_CONFIRMED });
    assertStatus(response, 200, "гостевая сессия");
    assertEqual(response.body.token.length, 43, "длина гостевого токена");
    assertEqual(response.body.username, "Guest", "имя гостя");
    assertCode(response, "auth.guest_welcome", "гостевая сессия");
    const profile = await client.get("/user/profile", { headers: client.bearer(response.body.token) });
    assertStatus(profile, 200, "профиль гостя");
    assertEqual(profile.body.id, 0, "id гостя");
    assertEqual(profile.body.is_guest, true, "гостевой флаг в профиле");
    const logout = await client.post("/user/logout", {}, { headers: client.bearer(response.body.token) });
    assertStatus(logout, 200, "выход гостя");
    assertEqual(logout.body.ok, true, "выход гостя вернул ok");
    const closed = await client.get("/user/profile", { headers: client.bearer(response.body.token) });
    assertStatus(closed, 401, "гостевая сессия после выхода");
});

test("auth: статус капчи и доверенный адрес", async () => {
    const client = createMainClient();
    const ip = uniqueIp();
    const otherIp = uniqueIp();
    const fresh = await client.post("/auth/captcha/status", undefined, { headers: { "x-real-ip": ip } });
    assertStatus(fresh, 200, "статус капчи для нового адреса");
    assertEqual(fresh.body.required, true, "новому адресу нужна капча");
    assertEqual(fresh.body.api_base, `http://127.0.0.1:${ports.captchaStub}`, "адрес сервиса капчи");
    const credentials = { username: uniqueName("authtrust"), password: PASSWORD, age_confirmed: AGE_CONFIRMED, captcha_telemetry: true };
    const registered = await client.post("/auth/register", credentials, { headers: withIp(ip) });
    assertStatus(registered, 200, "регистрация с капчи");
    const trusted = await client.post("/auth/captcha/status", undefined, { headers: { "x-real-ip": ip } });
    assertEqual(trusted.body.required, false, "после капчи адрес становится доверенным");
    const login = await client.post("/auth/login", { identifier: credentials.username, password: PASSWORD }, { headers: { "x-real-ip": ip } });
    assertStatus(login, 200, "вход с доверенного адреса без капчи");
    const otherStatus = await client.post("/auth/captcha/status", undefined, { headers: { "x-real-ip": otherIp } });
    assertEqual(otherStatus.body.required, true, "другому адресу по-прежнему нужна капча");
    const otherLogin = await client.post("/auth/login", { identifier: credentials.username, password: PASSWORD }, { headers: { "x-real-ip": otherIp } });
    assertStatus(otherLogin, 403, "вход с нового адреса без капчи");
    assertCode(otherLogin, "captcha.required", "вход с нового адреса без капчи");
});

test("auth: вход администратора требует ключ администратора", async () => {
    const client = createMainClient();
    const credentials = await registerUser(client);
    const plain = await client.post("/auth/login", { identifier: credentials.username, password: credentials.password }, captcha);
    assertStatus(plain, 200, "обычный вход до назначения администратором");
    await setMainAdminFlag(credentials.username);
    const noKey = await client.post("/auth/login", { identifier: credentials.username, password: credentials.password }, captcha);
    assertStatus(noKey, 401, "вход администратора без ключа");
    assertCode(noKey, "auth.invalid_login", "вход администратора без ключа");
    const wrongKey = await client.post("/auth/login", { identifier: credentials.username, password: credentials.password, admin_key: "wrong-admin-key" }, captcha);
    assertStatus(wrongKey, 401, "вход администратора с неверным ключом");
    assertCode(wrongKey, "auth.invalid_login", "вход администратора с неверным ключом");
    const rightKey = await client.post("/auth/login", { identifier: credentials.username, password: credentials.password, admin_key: secrets.admin }, captcha);
    assertStatus(rightKey, 200, "вход администратора с верным ключом");
    assertHasField(rightKey.body, "token", "вход администратора с верным ключом");
});

test("auth: полный сброс пароля", async () => {
    const client = createMainClient();
    const credentials = await registerUser(client);
    const oldToken = await loginUser(client, credentials);
    const ip = uniqueIp();
    const email = uniqueEmail();
    await bindEmail(client, oldToken, email);
    const newPassword = "NewPassword54321";

    const noBody = await client.post("/auth/password/reset/request", undefined, { headers: { "x-real-ip": ip } });
    assertStatus(noBody, 400, "запрос сброса без тела");
    assertCode(noBody, "common.empty_body", "запрос сброса без тела");
    const noIdentifier = await client.post("/auth/password/reset/request", {}, { headers: withIp(ip) });
    assertStatus(noIdentifier, 400, "запрос сброса без идентификатора");
    assertCode(noIdentifier, "auth.login_password_required", "запрос сброса без идентификатора");
    const noCaptcha = await client.post("/auth/password/reset/request", { identifier: credentials.username }, { headers: { "x-real-ip": ip } });
    assertStatus(noCaptcha, 403, "запрос сброса без капчи");
    assertCode(noCaptcha, "captcha.required", "запрос сброса без капчи");
    const sent = await client.post("/auth/password/reset/request", { identifier: credentials.username }, { headers: withIp(ip) });
    assertStatus(sent, 200, "запрос сброса пароля");
    assertEqual(sent.body.ok, true, "запрос сброса пароля вернул ok");
    assertCode(sent, "auth.reset_sent", "запрос сброса пароля");
    const mail = findStubEmail((item) => item.recipient_email === email && item.subject === "Сброс пароля sWorld");
    assertOk(mail !== null, "письмо с кодом сброса отправлено");
    const code = extractCode(mail.message, /Код для сброса пароля:\s*([A-Z0-9]+)/);
    assertEqual(code.length, 12, "длина кода сброса");

    const verify = (body) => client.post("/auth/password/reset/verify", body);
    const unknownUser = await verify({ identifier: uniqueName("nobody"), code });
    assertStatus(unknownUser, 400, "проверка кода несуществующего игрока");
    assertCode(unknownUser, "email.code_invalid", "проверка кода несуществующего игрока");
    const noCode = await verify({ identifier: credentials.username });
    assertStatus(noCode, 400, "проверка без кода");
    assertCode(noCode, "email.code_required", "проверка без кода");
    const wrongCode = await verify({ identifier: credentials.username, code: code === "AAAAAAAAAAAA" ? "BBBBBBBBBBBB" : "AAAAAAAAAAAA" });
    assertStatus(wrongCode, 400, "проверка с неверным кодом");
    assertCode(wrongCode, "email.code_invalid", "проверка с неверным кодом");
    const verified = await verify({ identifier: credentials.username, code: code.toLowerCase() });
    assertStatus(verified, 200, "проверка с кодом в нижнем регистре");
    assertEqual(verified.body.ok, true, "проверка кода вернула ok");
    assertEqual(verified.body.ticket.length, 32, "длина тикета сброса");
    const reused = await verify({ identifier: credentials.username, code });
    assertStatus(reused, 400, "повторное использование кода");
    assertCode(reused, "email.code_expired", "повторное использование кода");

    const confirm = (body) => client.post("/auth/password/reset/confirm", body);
    const ticket = verified.body.ticket;
    const noTicket = await confirm({ password: newPassword });
    assertStatus(noTicket, 400, "подтверждение без тикета");
    assertCode(noTicket, "email.ticket_invalid", "подтверждение без тикета");
    const unknownTicket = await confirm({ ticket: "Z".repeat(32), password: newPassword });
    assertStatus(unknownTicket, 400, "подтверждение с неизвестным тикетом");
    assertCode(unknownTicket, "email.ticket_invalid", "подтверждение с неизвестным тикетом");
    const shortPassword = await confirm({ ticket, password: "short" });
    assertStatus(shortPassword, 400, "подтверждение с коротким паролем");
    assertCode(shortPassword, "user.password_min_length", "подтверждение с коротким паролем");
    const longPassword = await confirm({ ticket, password: "n".repeat(51) });
    assertStatus(longPassword, 400, "подтверждение с длинным паролем");
    assertCode(longPassword, "user.password_max_length", "подтверждение с длинным паролем");
    const notString = await confirm({ ticket, password: 12345678 });
    assertStatus(notString, 400, "подтверждение с паролем не строкой");
    assertCode(notString, "user.password_not_string", "подтверждение с паролем не строкой");
    const confirmed = await confirm({ ticket, password: newPassword });
    assertStatus(confirmed, 200, "подтверждение сброса пароля");
    assertEqual(confirmed.body.ok, true, "подтверждение сброса вернуло ok");
    assertCode(confirmed, "auth.reset_done", "подтверждение сброса пароля");
    const reusedTicket = await confirm({ ticket, password: newPassword });
    assertStatus(reusedTicket, 400, "повторное использование тикета");
    assertCode(reusedTicket, "email.ticket_invalid", "повторное использование тикета");

    const oldSession = await client.get("/user/profile", { headers: client.bearer(oldToken) });
    assertStatus(oldSession, 401, "сессия после сброса пароля");
    const oldPassword = await client.post("/auth/login", { identifier: credentials.username, password: credentials.password }, captcha);
    assertStatus(oldPassword, 401, "вход со старым паролем");
    assertCode(oldPassword, "auth.invalid_login", "вход со старым паролем");
    const newPasswordLogin = await client.post("/auth/login", { identifier: credentials.username, password: newPassword }, captcha);
    assertStatus(newPasswordLogin, 200, "вход с новым паролем");
});

test("auth: лимит запросов сброса пароля на адрес", async () => {
    const client = createMainClient();
    const ip = uniqueIp();
    const identifier = uniqueName("authnobody");
    for (let attempt = 1; attempt <= 3; attempt += 1) {
        const response = await client.post("/auth/password/reset/request", { identifier }, { headers: withIp(ip) });
        assertStatus(response, 200, `запрос сброса №${attempt}`);
        assertCode(response, "auth.reset_sent", `запрос сброса №${attempt}`);
    }
    const fourth = await client.post("/auth/password/reset/request", { identifier }, { headers: withIp(ip) });
    assertStatus(fourth, 429, "четвёртый запрос сброса за час");
    assertCode(fourth, "auth.reset_limit", "четвёртый запрос сброса за час");
    const otherIp = await client.post("/auth/password/reset/request", { identifier }, { headers: withIp(uniqueIp()) });
    assertStatus(otherIp, 200, "лимит сброса считается отдельно для каждого адреса");
});

test("auth: лимит попыток ввода кода сброса", async () => {
    const client = createMainClient();
    const credentials = await registerUser(client);
    const token = await loginUser(client, credentials);
    const ip = uniqueIp();
    const email = uniqueEmail();
    await bindEmail(client, token, email);
    const code = await requestPasswordReset(client, credentials.username, email, ip);
    const wrong = code === "AAAAAAAAAAAA" ? "BBBBBBBBBBBB" : "AAAAAAAAAAAA";
    for (let attempt = 1; attempt <= 5; attempt += 1) {
        const response = await client.post("/auth/password/reset/verify", { identifier: credentials.username, code: wrong });
        assertStatus(response, 400, `попытка №${attempt}`);
        assertCode(response, "email.code_invalid", `попытка №${attempt}`);
    }
    const sixth = await client.post("/auth/password/reset/verify", { identifier: credentials.username, code: wrong });
    assertStatus(sixth, 429, "шестая попытка ввода кода");
    assertCode(sixth, "email.too_many_attempts", "шестая попытка ввода кода");
    const rightCode = await client.post("/auth/password/reset/verify", { identifier: credentials.username, code });
    assertStatus(rightCode, 400, "верный код после исчерпания попыток");
    assertCode(rightCode, "email.code_expired", "верный код после исчерпания попыток");
});

test("auth: список игровых серверов", async () => {
    const client = createMainClient();
    const response = await client.get("/server/all");
    assertStatus(response, 200, "список серверов");
    assertOk(Array.isArray(response.body), "список серверов является массивом");
});

test("auth: регистрация без согласия на телеметрию капчи отклоняется", async () => {
    const client = createMainClient();
    const response = await client.post("/auth/register", { username: uniqueName("authnotelemetry"), password: PASSWORD, age_confirmed: true }, captcha);
    assertStatus(response, 400, "регистрация без согласия на телеметрию");
    assertCode(response, "consent.telemetry_required", "регистрация без согласия на телеметрию");
    const wrongType = await client.post("/auth/register", { username: uniqueName("authbadtelemetry"), password: PASSWORD, age_confirmed: true, captcha_telemetry: "true" }, captcha);
    assertStatus(wrongType, 400, "регистрация с некорректным согласием на телеметрию");
    assertCode(wrongType, "consent.telemetry_required", "регистрация с некорректным согласием на телеметрию");
});

test("auth: регистрация без подтверждения возраста отклоняется", async () => {
    const client = createMainClient();
    const response = await client.post("/auth/register", { username: uniqueName("authnoage"), password: PASSWORD, captcha_telemetry: true }, captcha);
    assertStatus(response, 400, "регистрация без подтверждения возраста");
    assertCode(response, "user.age_confirm_required", "регистрация без подтверждения возраста");
});

test("auth: регистрация с некорректным подтверждением возраста отклоняется", async () => {
    const client = createMainClient();
    for (const ageConfirmed of ["true", 1, null, {}]) {
        const response = await client.post("/auth/register", { username: uniqueName("authbadage"), password: PASSWORD, age_confirmed: ageConfirmed, captcha_telemetry: true }, captcha);
        assertStatus(response, 400, `регистрация с подтверждением ${JSON.stringify(ageConfirmed)}`);
        assertCode(response, "user.age_confirm_required", `регистрация с подтверждением ${JSON.stringify(ageConfirmed)}`);
    }
});

test("auth: регистрация с отказом подтвердить возраст отклоняется", async () => {
    const client = createMainClient();
    const response = await client.post("/auth/register", { username: uniqueName("authyoung"), password: PASSWORD, age_confirmed: false, captcha_telemetry: true }, captcha);
    assertStatus(response, 403, "регистрация с отказом подтвердить возраст");
    assertCode(response, "user.age_too_young", "регистрация с отказом подтвердить возраст");
});

test("auth: регистрация с подтверждённым возрастом разрешена", async () => {
    const client = createMainClient();
    const response = await client.post("/auth/register", { username: uniqueName("authconfirmed"), password: PASSWORD, age_confirmed: true, captcha_telemetry: true }, captcha);
    assertStatus(response, 200, "регистрация с подтверждённым возрастом");
});

test("auth: гостевая сессия без подтверждения возраста отклоняется", async () => {
    const client = createMainClient();
    const noBody = await client.post("/auth/guest", {});
    assertStatus(noBody, 400, "гостевая сессия без подтверждения возраста");
    assertCode(noBody, "user.age_confirm_required", "гостевая сессия без подтверждения возраста");
    const wrongType = await client.post("/auth/guest", { age_confirmed: "true" });
    assertStatus(wrongType, 400, "гостевая сессия с некорректным подтверждением");
    assertCode(wrongType, "user.age_confirm_required", "гостевая сессия с некорректным подтверждением");
});

test("auth: гостевая сессия с отказом подтвердить возраст отклоняется", async () => {
    const client = createMainClient();
    const response = await client.post("/auth/guest", { age_confirmed: false });
    assertStatus(response, 403, "гостевая сессия с отказом подтвердить возраст");
    assertCode(response, "user.age_too_young", "гостевая сессия с отказом подтвердить возраст");
});