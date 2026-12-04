// tests/scenarios/auth.test.js
import { test } from "node:test";
import { createMainClient, registerUser, loginUser, createGuest, captchaHeaders, uniqueName } from "../lib/fixtures.js";
import { assertStatus, assertCode, assertEqual, assertOk, assertHasField } from "../lib/assert.js";

test("auth: регистрация нового пользователя", async () => {
    const client = createMainClient();
    const response = await client.post("/auth/register", { username: uniqueName("authreg"), password: "Password12345" }, { headers: captchaHeaders() });
    assertStatus(response, 200, "регистрация");
    assertEqual(response.body.ok, true, "регистрация вернула ok");
});

test("auth: повторная регистрация занятого никнейма", async () => {
    const client = createMainClient();
    const username = uniqueName("authdup");
    const first = await client.post("/auth/register", { username, password: "Password12345" }, { headers: captchaHeaders() });
    assertStatus(first, 200, "первая регистрация");
    const second = await client.post("/auth/register", { username, password: "Password12345" }, { headers: captchaHeaders() });
    assertStatus(second, 409, "повторная регистрация");
    assertCode(second, "user.nickname_taken", "повторная регистрация");
});

test("auth: слишком короткий никнейм", async () => {
    const client = createMainClient();
    const response = await client.post("/auth/register", { username: "ab", password: "Password12345" }, { headers: captchaHeaders() });
    assertStatus(response, 400, "короткий никнейм");
    assertCode(response, "user.nickname_length", "короткий никнейм");
});

test("auth: никнейм с недопустимыми символами", async () => {
    const client = createMainClient();
    const response = await client.post("/auth/register", { username: "bad name!", password: "Password12345" }, { headers: captchaHeaders() });
    assertStatus(response, 400, "никнейм с символами");
    assertCode(response, "user.nickname_format", "никнейм с символами");
});

test("auth: слишком короткий пароль", async () => {
    const client = createMainClient();
    const response = await client.post("/auth/register", { username: uniqueName("authpass"), password: "short" }, { headers: captchaHeaders() });
    assertStatus(response, 400, "короткий пароль");
    assertCode(response, "user.password_min_length", "короткий пароль");
});

test("auth: регистрация без капчи", async () => {
    const client = createMainClient();
    const response = await client.post("/auth/register", { username: uniqueName("authcap"), password: "Password12345" });
    assertStatus(response, 403, "регистрация без капчи");
    assertCode(response, "captcha.required", "регистрация без капчи");
});

test("auth: запрос от не-браузерного клиента", async () => {
    const client = createMainClient();
    const response = await client.post("/auth/register", { username: uniqueName("authbot"), password: "Password12345" }, { headers: { "user-agent": "curl/8.0.1" } });
    assertStatus(response, 403, "не браузерный клиент");
    assertCode(response, "common.browser_only", "не браузерный клиент");
});

test("auth: успешный вход", async () => {
    const client = createMainClient();
    const credentials = { username: uniqueName("authlogin"), password: "Password12345" };
    await registerUser(client, credentials);
    const token = await loginUser(client, credentials);
    assertEqual(token.length, 43, "длина токена");
});

test("auth: вход с неверным паролем", async () => {
    const client = createMainClient();
    const credentials = { username: uniqueName("authwrong"), password: "Password12345" };
    await registerUser(client, credentials);
    const response = await client.post("/auth/login", { identifier: credentials.username, password: "WrongPassword999" }, { headers: captchaHeaders() });
    assertStatus(response, 401, "неверный пароль");
    assertCode(response, "auth.invalid_login", "неверный пароль");
});

test("auth: вход несуществующего пользователя", async () => {
    const client = createMainClient();
    const response = await client.post("/auth/login", { identifier: uniqueName("nouser"), password: "Password12345" }, { headers: captchaHeaders() });
    assertStatus(response, 401, "несуществующий пользователь");
    assertCode(response, "auth.invalid_login", "несуществующий пользователь");
});

test("auth: вход без логина и пароля", async () => {
    const client = createMainClient();
    const response = await client.post("/auth/login", {});
    assertStatus(response, 400, "вход без данных");
    assertCode(response, "auth.login_password_required", "вход без данных");
});

test("auth: гостевая сессия", async () => {
    const client = createMainClient();
    const token = await createGuest(client);
    assertEqual(token.length, 43, "длина гостевого токена");
    const profile = await client.get("/user/profile", { headers: client.bearer(token) });
    assertStatus(profile, 200, "профиль гостя");
    assertOk(profile.body.is_guest === true || profile.body.is_guest === 1, "гостевой флаг в профиле");
});

test("auth: список игровых серверов", async () => {
    const client = createMainClient();
    const response = await client.get("/server/all");
    assertStatus(response, 200, "список серверов");
    assertOk(Array.isArray(response.body), "список серверов является массивом");
});