// client/js/game/websockets.js
import LuaSer from '/js/game/luaser.js';

const wsProtocol = window.location.protocol === 'https:' ? 'wss:' : 'ws:';

let websocket;
const pendingRequests = new Map();

const sendMessage = (type, payload = {}) => {
    const message = LuaSer.encode({ type, ...payload });
    if (websocket && websocket.readyState === WebSocket.OPEN) {
        try {
            websocket.send(message);
        } catch (error) {
            console.error(`Failed to send message: ${error.message}`);
        }
    } else {
        console.error("WebSocket is not open");
    }
};

const sendAsyncMessage = (type, payload = {}, timeout = 10000) => {
    const request_id = crypto.randomUUID();
    const message = LuaSer.encode({ type, request_id, ...payload });
    return new Promise((resolve, reject) => {
        pendingRequests.set(request_id, { resolve, reject });
        if (!websocket || websocket.readyState !== WebSocket.OPEN) {
            pendingRequests.delete(request_id);
            reject(new Error("WebSocket is not open"));
            return;
        }
        try {
            websocket.send(message);
        } catch (error) {
            pendingRequests.delete(request_id);
            reject(new Error(`Failed to send message: ${error.message}`));
            return;
        }
        const timeoutId = setTimeout(() => {
            if (pendingRequests.has(request_id)) {
                pendingRequests.delete(request_id);
                reject(new Error(`Request ${request_id} timed out`));
            }
        }, timeout);
        pendingRequests.get(request_id).timeoutId = timeoutId;
    });
};

const sendCallbackMessage = (type, callback, payload = {}, timeout = 10000) => {
    const request_id = crypto.randomUUID();
    const message = LuaSer.encode({ type, request_id, ...payload });
    if (!websocket || websocket.readyState !== WebSocket.OPEN) {
        callback(new Error("WebSocket is not open"), null);
        return;
    }
    pendingRequests.set(request_id, {
        callback,
        timeoutId: setTimeout(() => {
            if (pendingRequests.has(request_id)) {
                pendingRequests.delete(request_id);
                callback(new Error(`Request ${request_id} timed out`), null);
            }
        }, timeout)
    });
    try {
        websocket.send(message);
    } catch (error) {
        pendingRequests.delete(request_id);
        callback(new Error(`Failed to send message: ${error.message}`), null);
    }
};

const connectWebSocket = (handle_message, currentToken) => {
    return new Promise((resolve, reject) => {
        const wsUrl = `${wsProtocol}//${window.location.host}/game/connect`;
        websocket = new WebSocket(wsUrl);
        websocket.binaryType = "arraybuffer";

        websocket.onopen = async () => {
            console.log("WebSocket connected");
            websocket.send(currentToken);
            resolve();
        };

        websocket.onmessage = async (event) => {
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
                if (errorKey.startsWith('common.') ||
                    errorKey.startsWith('auth.') ||
                    errorKey.startsWith('main.')) {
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
                if (request.resolve) {
                    const { resolve, timeoutId } = request;
                    clearTimeout(timeoutId);
                    pendingRequests.delete(data.request_id);
                    resolve(data);
                } else if (request.callback) {
                    clearTimeout(request.timeoutId);
                    pendingRequests.delete(data.request_id);
                    request.callback(null, data);
                }
                return;
            }

            handle_message(data);
        };

        websocket.onerror = (error) => {
            console.error("WebSocket error:", error);
            for (const [request_id, request] of pendingRequests) {
                clearTimeout(request.timeoutId);
                if (request.reject) {
                    request.reject(new Error(`WebSocket error for request ${request_id}: ${error.message}`));
                } else if (request.callback) {
                    request.callback(new Error(`WebSocket error for request ${request_id}: ${error.message}`), null);
                }
            }
            pendingRequests.clear();
            reject(error);
        };

        websocket.onclose = (event) => {
            console.log(`WebSocket closed with code: ${event.code}`);
            for (const [request_id, request] of pendingRequests) {
                clearTimeout(request.timeoutId);
                if (request.reject) {
                    request.reject(new Error(`WebSocket closed before receiving response for request ${request_id}`));
                } else if (request.callback) {
                    request.callback(new Error(`WebSocket closed before receiving response for request ${request_id}`), null);
                }
            }
            pendingRequests.clear();
            if (event.code === 4001 || event.code === 4004) {
                localStorage.removeItem('auth');
                window.location.href = 'index.html';
            } else if (event.code !== 1000) {
                setTimeout(() => {
                    connectWebSocket(handle_message, currentToken);
                }, 3000);
            }
        };
    });
};

export { sendAsyncMessage, sendMessage, sendCallbackMessage, connectWebSocket };