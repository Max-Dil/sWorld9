// tests/lib/ws.js
import WebSocket from "ws";
import { encode, decode } from "./luaser.js";
import { gameWsUrl } from "../infra/env.js";

let requestCounter = 0;

export class GameConnection {
    constructor() {
        this.ws = null;
        this.tickInfo = null;
        this.events = [];
        this.waiters = [];
        this.pending = new Map();
        this.closeInfo = null;
        this.closed = false;
    }

    async open(token, timeoutMs = 15000, extraHeaders = {}) {
        this.ws = new WebSocket(gameWsUrl, { headers: { "user-agent": "sWorldIntegrationTests/1.0", ...extraHeaders } });
        this.ws.binaryType = "nodebuffer";
        this.ws.on("message", (data, isBinary) => {
            let message = null;
            try {
                message = decode(isBinary ? data : Buffer.from(data));
            } catch (err) {
                this.events.push({ type: "decode_failed", error: err.message });
                return;
            }
            if (message && typeof message === "object" && message.request_id) {
                const waiter = this.pending.get(message.request_id);
                if (waiter) {
                    clearTimeout(waiter.timer);
                    this.pending.delete(message.request_id);
                    waiter.resolve(message);
                }
            } else {
                this.events.push(message);
                const remaining = [];
                for (const waiter of this.waiters) {
                    if (waiter.type === (message && message.type)) {
                        clearTimeout(waiter.timer);
                        waiter.resolve(message);
                    } else {
                        remaining.push(waiter);
                    }
                }
                this.waiters = remaining;
            }
        });
        this.ws.on("close", (code, reason) => {
            this.closed = true;
            this.closeInfo = { code, reason: reason.toString() };
            for (const waiter of this.pending.values()) {
                clearTimeout(waiter.timer);
                waiter.reject(new Error(`WS закрыт до ответа: код ${code}, причина "${reason.toString()}"`));
            }
            this.pending.clear();
            const eventWaiters = this.waiters;
            this.waiters = [];
            for (const waiter of eventWaiters) {
                clearTimeout(waiter.timer);
                waiter.reject(new Error(`WS закрыт в ожидании события: код ${code}`));
            }
        });
        this.ws.on("error", () => {});
        await new Promise((resolve, reject) => {
            const timer = setTimeout(() => reject(new Error(`WS: соединение с ${gameWsUrl} не открылось за ${timeoutMs / 1000} с`)), timeoutMs);
            this.ws.once("open", () => {
                clearTimeout(timer);
                resolve();
            });
            this.ws.once("error", (err) => {
                clearTimeout(timer);
                reject(new Error(`WS: ошибка соединения с ${gameWsUrl}: ${err.message}`));
            });
        });

        this.ws.send(token, { binary: false });

        this.tickInfo = await new Promise((resolve, reject) => {
            const timer = setTimeout(() => reject(new Error(`WS: tick_info не получен за ${timeoutMs / 1000} с после отправки токена`)), timeoutMs);
            this.ws.once("message", (data) => {
                clearTimeout(timer);
                try {
                    resolve(decode(data));
                } catch (err) {
                    reject(new Error(`WS: не удалось декодировать tick_info: ${err.message}`));
                }
            });
            this.ws.on("close", (code, reason) => {
                clearTimeout(timer);
                reject(new Error(`WS: соединение закрыто при аутентификации: код ${code}, причина "${reason.toString()}"`));
            });
        });
        return this;
    }

    request(type, payload = {}, timeoutMs = 10000) {
        const requestId = `rq${++requestCounter}`;
        const message = { type, request_id: requestId, ...payload };
        return new Promise((resolve, reject) => {
            const timer = setTimeout(() => {
                this.pending.delete(requestId);
                reject(new Error(`WS ${type}: ответ не получен за ${timeoutMs / 1000} с`));
            }, timeoutMs);
            this.pending.set(requestId, { resolve, reject, timer });
            this.ws.send(encode(message), { binary: true }, (err) => {
                if (err) {
                    clearTimeout(timer);
                    this.pending.delete(requestId);
                    reject(new Error(`WS ${type}: ошибка отправки: ${err.message}`));
                }
            });
        });
    }

    async sendOnly(type, payload = {}, waitMs = 800) {
        const requestId = `rq${++requestCounter}`;
        const message = { type, request_id: requestId, ...payload };
        await new Promise((resolve, reject) => {
            this.ws.send(encode(message), { binary: true }, (err) => {
                if (err) reject(new Error(`WS ${type}: ошибка отправки: ${err.message}`));
                else resolve();
            });
        });
        await new Promise((resolve) => setTimeout(resolve, waitMs));
    }

    waitEvent(type, timeoutMs = 10000) {
        for (const message of this.events) {
            if (message && message.type === type) return Promise.resolve(message);
        }
        return new Promise((resolve, reject) => {
            const timer = setTimeout(() => {
                this.waiters = this.waiters.filter((w) => w.timer !== timer);
                reject(new Error(`WS: событие "${type}" не получено за ${timeoutMs / 1000} с`));
            }, timeoutMs);
            this.waiters.push({ type, timer, resolve, reject });
        });
    }

    async close() {
        if (this.closed || !this.ws) return;
        const ws = this.ws;
        await new Promise((resolve) => {
            if (ws.readyState === WebSocket.CLOSED) return resolve();
            ws.once("close", resolve);
            ws.close(1000, "test_done");
            setTimeout(resolve, 3000);
        });
    }
}