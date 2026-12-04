// tests/lib/assert.js
import assert from "node:assert/strict";

export const assertOk = (condition, label) => {
    assert.ok(condition, label);
};

export const assertEqual = (actual, expected, label) => {
    assert.equal(actual, expected, `${label}: ожидание ${JSON.stringify(expected)}, факт ${JSON.stringify(actual)}`);
};

export const assertStatus = (response, expected, label) => {
    assert.equal(
        response.status,
        expected,
        `${label}: HTTP статус — ожидание ${expected}, факт ${response.status}, тело: ${JSON.stringify(response.body)}`
    );
};

export const assertCode = (response, expected, label) => {
    assert.equal(
        response.body && response.body.code,
        expected,
        `${label}: код ошибки i18n — ожидание "${expected}", факт "${response.body && response.body.code}", HTTP ${response.status}, тело: ${JSON.stringify(response.body)}`
    );
};

export const assertWsError = (message, expected, label) => {
    assert.equal(
        message && message.error,
        expected,
        `${label}: код ошибки WS — ожидание "${expected}", факт "${message && message.error}", сообщение: ${JSON.stringify(message)}`
    );
};

export const assertHasField = (object, field, label) => {
    assert.ok(
        object !== null && typeof object === "object" && field in object,
        `${label}: поле "${field}" отсутствует в ответе: ${JSON.stringify(object)}`
    );
};