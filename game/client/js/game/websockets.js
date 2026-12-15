// client/js/game/websockets.js
import LuaSer from '/js/game/luaser.js';

const wsProtocol = window.location.protocol === 'https:' ? 'wss:' : 'ws:';
const isLocal = window.location.hostname === 'localhost'
    || window.location.hostname === '127.0.0.1'
    || window.location.hostname === 'test.localhost';
const MAIN_URL = isLocal ? 'http://127.0.0.1:8080' : 'https://nesworld.ru';
const pendingRequests = new Map();

let websocket;

const sendMessage = (type, payload = {}) => {
    const message = LuaSer.encode({ type, ...payload });
    if (!websocket || websocket.readyState !== WebSocket.OPEN) {
        console.error(`[websockets] Socket is not open: ${type}`);
        return;
    }
    try {
        websocket.send(message);
    } catch (error) {
        console.error(`[websockets] Failed to send ${type}: ${error.message}`);
    }
};

const sendAsyncMessage = (type, payload = {}, timeout = 10000) => {
    const request_id = crypto.randomUUID();
    const message = LuaSer.encode({ type, request_id, ...payload });
    return new Promise((resolve, reject) => {
        if (!websocket || websocket.readyState !== WebSocket.OPEN) {
            console.error(`[websockets] Socket is not open: ${type} (${request_id})`);
            reject(new Error(window.i18n.t("ws.not_open")));
            return;
        }
        const timeoutId = setTimeout(() => {
            if (pendingRequests.has(request_id)) {
                pendingRequests.delete(request_id);
                console.error(`[websockets] Timeout after ${timeout}ms: ${type} (${request_id})`);
                reject(new Error(window.i18n.t("ws.timeout")));
            }
        }, timeout);
        pendingRequests.set(request_id, { resolve, reject, timeoutId });
        try {
            websocket.send(message);
        } catch (error) {
            clearTimeout(timeoutId);
            pendingRequests.delete(request_id);
            console.error(`[websockets] Failed to send ${type} (${request_id}): ${error.message}`);
            reject(new Error(window.i18n.t("ws.send_failed")));
        }
    });
};

const sendCallbackMessage = (type, callback, payload = {}, timeout = 10000) => {
    const request_id = crypto.randomUUID();
    const message = LuaSer.encode({ type, request_id, ...payload });
    if (!websocket || websocket.readyState !== WebSocket.OPEN) {
        console.error(`[websockets] Socket is not open: ${type} (${request_id})`);
        callback(new Error(window.i18n.t("ws.not_open")), null);
        return;
    }
    const timeoutId = setTimeout(() => {
        if (pendingRequests.has(request_id)) {
            pendingRequests.delete(request_id);
            console.error(`[websockets] Timeout after ${timeout}ms: ${type} (${request_id})`);
            callback(new Error(window.i18n.t("ws.timeout")), null);
        }
    }, timeout);
    pendingRequests.set(request_id, { callback, timeoutId });
    try {
        websocket.send(message);
    } catch (error) {
        clearTimeout(timeoutId);
        pendingRequests.delete(request_id);
        console.error(`[websockets] Failed to send ${type} (${request_id}): ${error.message}`);
        callback(new Error(window.i18n.t("ws.send_failed")), null);
    }
};

const closeWebSocket = () => {
    if (!websocket || websocket.readyState === WebSocket.CLOSED) return;
    websocket.onclose = null;
    websocket.close(1000);
    websocket = null;
};

const connectWebSocket = (handle_message, currentToken) => {
    return new Promise((resolve, reject) => {
        websocket = new WebSocket(`${wsProtocol}//${window.location.host}/game/connect`);
        websocket.binaryType = "arraybuffer";

        websocket.onopen = () => {
            websocket.send(currentToken);
            resolve();
        };

        websocket.onmessage = (event) => {
            let data;
            try {
                data = LuaSer.decode(event.data);
            } catch (err) {
                console.error("Failed to decode LuaSer payload:", err);
                return;
            }

            if (data.error) {
                const errorKey = String(data.error);
                console.error("WebSocket error:", errorKey, "Request ID:", data.request_id || "N/A", data);
                if (errorKey.startsWith('auth.') || errorKey.startsWith('main.')) {
                    websocket.close();
                    window.location.href = 'index.html';
                    return;
                }
                const translated = (window.i18n && window.i18n.t) ? window.i18n.t(errorKey) : errorKey;
                if (data.request_id && pendingRequests.has(data.request_id)) {
                    const request = pendingRequests.get(data.request_id);
                    clearTimeout(request.timeoutId);
                    pendingRequests.delete(data.request_id);
                    if (request.resolve) {
                        request.reject(new Error(translated));
                    } else if (request.callback) {
                        request.callback(new Error(translated), null);
                    }
                }
                return;
            }

            if (data.request_id && pendingRequests.has(data.request_id)) {
                const request = pendingRequests.get(data.request_id);
                clearTimeout(request.timeoutId);
                pendingRequests.delete(data.request_id);
                if (request.resolve) {
                    request.resolve(data);
                } else if (request.callback) {
                    request.callback(null, data);
                }
                return;
            }

            handle_message(data);
        };

        websocket.onerror = (error) => {
            console.error("WebSocket error:", error);
            const errorMessage = window.i18n.t("ws.connection_error");
            for (const request of pendingRequests.values()) {
                clearTimeout(request.timeoutId);
                if (request.resolve) {
                    request.reject(new Error(errorMessage));
                } else if (request.callback) {
                    request.callback(new Error(errorMessage), null);
                }
            }
            pendingRequests.clear();
            reject(error);
        };

        websocket.onclose = (event) => {
            console.log(`WebSocket closed with code: ${event.code}`);
            const errorMessage = window.i18n.t("ws.connection_closed");
            for (const request of pendingRequests.values()) {
                clearTimeout(request.timeoutId);
                if (request.reject) {
                    request.reject(new Error(errorMessage));
                } else if (request.callback) {
                    request.callback(new Error(errorMessage), null);
                }
            }
            pendingRequests.clear();
            if (event.code === 4001) {
                localStorage.removeItem('authToken');
                sessionStorage.removeItem('authToken');
                window.location.href = 'index.html';
            } else if (event.code === 4004) {
                localStorage.removeItem('authToken');
                sessionStorage.removeItem('authToken');
                window.location.href = MAIN_URL;
            } else if (event.code !== 1000) {
                setTimeout(() => {
                    connectWebSocket(handle_message, currentToken);
                }, 3000);
            }
        };
    });
};

export { sendAsyncMessage, sendMessage, sendCallbackMessage, connectWebSocket, closeWebSocket, MAIN_URL };