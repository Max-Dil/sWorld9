// tests/lib/fixtures.js
import { mainBaseUrl, gameBaseUrl } from "../infra/env.js";
import { createHttpClient } from "./http.js";
import { GameConnection } from "./ws.js";
import { assertStatus, assertHasField } from "./assert.js";

let counter = 0;

export const uniqueName = (prefix) => {
    counter += 1;
    const stamp = Date.now().toString(36);
    const suffix = `${stamp}${counter}`.slice(-10);
    const name = `${prefix}_${suffix}`;
    return name.slice(0, 20);
};

export const captchaHeaders = () => ({
    "x-captcha-token": "test-captcha-token",
    "x-captcha-signature": "test-captcha-signature"
});

export function createMainClient() {
    return createHttpClient(mainBaseUrl);
}

export function createGameClient() {
    return createHttpClient(gameBaseUrl);
}

export async function registerUser(mainClient, { username, password } = {}) {
    const name = username || uniqueName("tester");
    const pass = password || `Pass${name}12345`;
    const response = await mainClient.post("/auth/register", { username: name, password: pass }, { headers: captchaHeaders() });
    assertStatus(response, 200, `регистрация ${name}`);
    return { username: name, password: pass };
}

export async function loginUser(mainClient, { username, password }) {
    const response = await mainClient.post("/auth/login", { identifier: username, password }, { headers: captchaHeaders() });
    assertStatus(response, 200, `вход ${username}`);
    assertHasField(response.body, "token", `вход ${username}`);
    return response.body.token;
}

export async function createGuest(mainClient) {
    const response = await mainClient.post("/auth/guest");
    assertStatus(response, 200, "гостевая сессия");
    assertHasField(response.body, "token", "гостевая сессия");
    return response.body.token;
}

export async function exchangeCodeForToken(gameClient, mainClient, mainToken) {
    const codeResponse = await mainClient.get("/server/connect", { headers: mainClient.bearer(mainToken) });
    assertStatus(codeResponse, 200, "получение кода авторизации");
    assertHasField(codeResponse.body, "code", "получение кода авторизации");
    const connectResponse = await gameClient.get(`/auth/connect/${codeResponse.body.code}`);
    assertStatus(connectResponse, 200, "обмен кода на сессию game");
    assertHasField(connectResponse.body, "token", "обмен кода на сессию game");
    return { token: connectResponse.body.token, user: connectResponse.body.user };
}

export async function connectGameWs(token, extraHeaders = {}) {
    return new GameConnection().open(token, 15000, extraHeaders);
}

export async function createFullUser({ spawn = false } = {}) {
    const mainClient = createMainClient();
    const credentials = await registerUser(mainClient);
    const mainToken = await loginUser(mainClient, credentials);
    const gameClient = createGameClient();
    const { token, user } = await exchangeCodeForToken(gameClient, mainClient, mainToken);
    const connection = await connectGameWs(token);
    if (spawn) {
        const response = await connection.request("user_spawn", { language: "en" });
        return { mainClient, gameClient, credentials, mainToken, token, user, connection, spawnResponse: response };
    }
    return { mainClient, gameClient, credentials, mainToken, token, user, connection };
}

export async function finishUser(context) {
    if (context.connection) await context.connection.close();
    context.mainClient = null;
    context.gameClient = null;
}