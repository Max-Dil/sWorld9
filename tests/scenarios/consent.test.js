// tests/scenarios/consent.test.js
import { test } from "node:test";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { createMainClient, createMainUser, createGuest, registerUser, loginUser, captchaHeaders } from "../lib/fixtures.js";
import { postgresExec, postgresUpdate } from "../lib/db.js";
import { assertStatus, assertCode, assertEqual, assertOk } from "../lib/assert.js";
import { repoRoot } from "../infra/env.js";

const policyVersion = (() => {
    const source = readFileSync(join(repoRoot, "main/config/legal.lua"), "utf8");
    const match = source.match(/policy_version\s*=\s*"([^"]+)"/);
    return match ? match[1] : "";
})();

const consentCount = (username) => {
    const output = postgresExec(
        `SELECT count(*) FROM consents WHERE user_id = (SELECT id FROM users WHERE username = '${username}');`
    ).trim();
    return Number(output);
};

test("consent: новый пользователь получает актуальную версию и согласие на телеметрию", async () => {
    const user = await createMainUser();
    const response = await user.mainClient.get("/consent/status", { headers: user.mainClient.bearer(user.mainToken) });
    assertStatus(response, 200, "статус согласия");
    assertEqual(response.body.version, policyVersion, "версия документа совпадает с config/legal.lua");
    assertEqual(response.body.required, false, "повторное согласие не требуется");
    assertEqual(response.body.captcha_telemetry, true, "согласие на телеметрию выдано при регистрации");
    assertEqual(response.body.guest, false, "пользователь не гость");
});

test("consent: статус согласия без токена отклоняется", async () => {
    const client = createMainClient();
    const response = await client.get("/consent/status");
    assertStatus(response, 401, "статус согласия без токена");
    assertCode(response, "common.not_authorized", "статус согласия без токена");
});

test("consent: гостевая сессия получает гостевой статус", async () => {
    const client = createMainClient();
    const token = await createGuest(client);
    const response = await client.get("/consent/status", { headers: client.bearer(token) });
    assertStatus(response, 200, "статус согласия гостя");
    assertEqual(response.body.guest, true, "гостевой статус");
    assertEqual(response.body.required, false, "гостю повторное согласие не требуется");
});

test("consent: принятие телеметрии капчи фиксируется в базе", async () => {
    const user = await createMainUser();
    const accepted = await user.mainClient.post("/consent/accept", { captcha_telemetry: true }, { headers: user.mainClient.bearer(user.mainToken) });
    assertStatus(accepted, 200, "принятие согласия");

    const status = await user.mainClient.get("/consent/status", { headers: user.mainClient.bearer(user.mainToken) });
    assertStatus(status, 200, "статус после принятия");
    assertEqual(status.body.captcha_telemetry, true, "телеметрия включена");

    const flag = postgresExec(
        `SELECT consent_captcha_telemetry FROM users WHERE username = '${user.credentials.username}';`
    ).trim();
    assertEqual(flag, "t", "флаг телеметрии в базе");

    assertOk(consentCount(user.credentials.username) >= 3, "записи о согласиях созданы");
});

test("consent: отзыв телеметрии снимает флаг", async () => {
    const user = await createMainUser();
    await user.mainClient.post("/consent/accept", { captcha_telemetry: true }, { headers: user.mainClient.bearer(user.mainToken) });
    const revoked = await user.mainClient.post("/consent/accept", { captcha_telemetry: false }, { headers: user.mainClient.bearer(user.mainToken) });
    assertStatus(revoked, 200, "отзыв телеметрии");

    const flag = postgresExec(
        `SELECT consent_captcha_telemetry FROM users WHERE username = '${user.credentials.username}';`
    ).trim();
    assertEqual(flag, "f", "флаг телеметрии снят");

    const kinds = postgresExec(
        `SELECT kind FROM consents WHERE user_id = (SELECT id FROM users WHERE username = '${user.credentials.username}') ORDER BY id;`
    ).trim().split(/\r?\n/);
    assertOk(kinds.includes("captcha_telemetry"), "запись о выдаче согласия");
    assertOk(kinds.includes("captcha_telemetry_revoke"), "запись об отзыве согласия");
});

test("consent: смена версии политики требует повторного согласия", async () => {
    const user = await createMainUser();
    const staleVersion = policyVersion === "0.9" ? "0.8" : "0.9";
    postgresUpdate(`UPDATE users SET consent_policy_version = '${staleVersion}' WHERE username = '${user.credentials.username}';`);

    const required = await user.mainClient.get("/consent/status", { headers: user.mainClient.bearer(user.mainToken) });
    assertStatus(required, 200, "статус после смены версии");
    assertEqual(required.body.required, true, "повторное согласие требуется");

    const accepted = await user.mainClient.post("/consent/accept", {}, { headers: user.mainClient.bearer(user.mainToken) });
    assertStatus(accepted, 200, "повторное согласие");

    const after = await user.mainClient.get("/consent/status", { headers: user.mainClient.bearer(user.mainToken) });
    assertEqual(after.body.required, false, "повторное согласие снято");
});

test("consent: предупреждение меню о неактивных аккаунтах совпадает со сроком из retention.lua", async () => {
    const retention = readFileSync(join(repoRoot, "main/config/retention.lua"), "utf8");
    const inactiveDays = Number(retention.match(/inactive_account_days\s*=\s*(\d+)/)[1]);

    for (const locale of ["ru", "en"]) {
        const source = readFileSync(join(repoRoot, `main/client/js/i18n/locales/${locale}.js`), "utf8");
        const warning = source.match(/"menu\.inactivity_warning":\s*"([^"]+)"/)[1];
        const statedDays = warning.match(/(\d+)\s*(?:дн|day)/i);
        assertOk(!statedDays || Number(statedDays[1]) === inactiveDays, `${locale}: число дней в предупреждении меню равно ${inactiveDays} из retention.lua`);
        assertEqual(/год|year/i.test(warning), inactiveDays === 365, `${locale}: «год» в предупреждении меню только при сроке 365 дней`);
    }
});

test("consent: принятие cookie фиксируется для анонимного посетителя", async () => {
    const client = createMainClient();
    const before = Number(postgresExec("SELECT count(*) FROM consents WHERE kind = 'cookie';").trim());
    const response = await client.post("/consent/cookie", {});
    assertStatus(response, 200, "принятие cookie");
    const after = Number(postgresExec("SELECT count(*) FROM consents WHERE kind = 'cookie';").trim());
    assertEqual(after, before + 1, "запись о cookie создана");
});

test("consent: регистрация фиксирует согласие с условиями и капчей", async () => {
    const client = createMainClient();
    const credentials = await registerUser(client);
    const kinds = postgresExec(
        `SELECT kind FROM consents WHERE user_id = (SELECT id FROM users WHERE username = '${credentials.username}') ORDER BY id;`
    ).trim().split(/\r?\n/);
    assertOk(kinds.includes("terms"), "запись о согласии с условиями");
    assertOk(kinds.includes("captcha_telemetry"), "запись о согласии на телеметрию");

    const birth = postgresExec(`SELECT count(*) FROM users WHERE username = '${credentials.username}' AND birth_date IS NULL;`).trim();
    assertEqual(birth, "1", "дата рождения не сохраняется");

    const login = await loginUser(client, credentials);
    assertOk(typeof login === "string" && login.length > 0, "вход после регистрации");
});