// client/js/game/audio_cache.js
const DB_NAME = 'AudioCache';
const DB_VERSION = 1;
const SFX_STORE = 'sfx';
const META_STORE = 'metadata';
const CACHE_VERSION = '1.1';

let db = null;
let enabled = 'indexedDB' in window;

function openDatabase() {
    return new Promise((resolve) => {
        let request;
        try {
            request = indexedDB.open(DB_NAME, DB_VERSION);
        } catch (err) {
            console.error('[game/client/js/game/audio_cache.js] Error:', err);
            resolve(null);
            return;
        }
        request.onerror = () => resolve(null);
        request.onblocked = () => resolve(null);
        request.onsuccess = (event) => resolve(event.target.result);
        request.onupgradeneeded = (event) => {
            const database = event.target.result;
            if (!database.objectStoreNames.contains(SFX_STORE)) database.createObjectStore(SFX_STORE);
            if (!database.objectStoreNames.contains(META_STORE)) database.createObjectStore(META_STORE);
        };
    });
}

function readValue(storeName, key) {
    return new Promise((resolve) => {
        const request = db.transaction([storeName], 'readonly').objectStore(storeName).get(key);
        request.onsuccess = () => resolve(request.result === undefined ? null : request.result);
        request.onerror = () => resolve(null);
    });
}

function writeValue(storeName, key, value) {
    return new Promise((resolve) => {
        const request = db.transaction([storeName], 'readwrite').objectStore(storeName).put(value, key);
        request.onsuccess = () => resolve(true);
        request.onerror = () => resolve(false);
    });
}

function clearStore(storeName) {
    return new Promise((resolve) => {
        const request = db.transaction([storeName], 'readwrite').objectStore(storeName).clear();
        request.onsuccess = () => resolve(true);
        request.onerror = () => resolve(false);
    });
}

export async function initAudioCache() {
    if (!enabled || db) return;
    db = await openDatabase();
    if (!db) {
        enabled = false;
        return;
    }
    const version = await readValue(META_STORE, 'version');
    if (version === CACHE_VERSION) return;
    await clearStore(SFX_STORE);
    await writeValue(META_STORE, 'version', CACHE_VERSION);
}

export const audioCacheReady = initAudioCache();

export function readAudioBlob(name) {
    if (!db) return Promise.resolve(null);
    return readValue(SFX_STORE, name);
}

export function writeAudioBlob(name, blob) {
    if (!db) return Promise.resolve(false);
    return writeValue(SFX_STORE, name, blob);
}