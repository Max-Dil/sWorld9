// client/js/game/server_time.js
const SYNC_INTERVAL_MS = 5000;

let offsetMs = 0;
let lastSyncAt = 0;

function setServerTime(serverSeconds) {
    if (typeof serverSeconds !== 'number' || !Number.isFinite(serverSeconds) || serverSeconds <= 0) return;
    offsetMs = serverSeconds * 1000 - Date.now();
    lastSyncAt = Date.now();
}

function serverNowMs() {
    return Date.now() + offsetMs;
}

function serverNowSec() {
    return Math.floor(serverNowMs() / 1000);
}

function isSynced() {
    return lastSyncAt > 0 && Date.now() - lastSyncAt < SYNC_INTERVAL_MS * 3;
}

export { setServerTime, serverNowMs, serverNowSec, isSynced, SYNC_INTERVAL_MS };
