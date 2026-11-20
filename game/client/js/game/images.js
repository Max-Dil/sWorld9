// client/js/game/images.js
import { showNotification } from '/js/game/notifications.js';
const images_path = {
    version: "1.0",
    buildings: {
        logger: { path: "logger", name: ".png", count: 4 },
        quarry: { path: "quarry", name: ".png", count: 4 },
        metallurgical: { path: "metallurgical", name: ".png", count: 4 },
        gold: { path: "gold", name: ".png", count: 4 },
        capital: { path: "capital", name: ".png", count: 5 },
        housing: { path: "housing", name: ".png", count: 4 },
        bank: { path: "bank", name: ".png", count: 4 },
        barracks: { path: "barracks", name: ".png", count: 4 },
        fortress: { path: "fortress", name: ".png", count: 4 },
        tank: { path: "tank", name: ".png", count: 4 },
        warehouse: { path: "warehouse", name: ".png", count: 4 },
        gunner: { path: "gunner", name: ".png", count: 4 },
    },
    other: ["artillery.png", "recruit.png", "icon_gold.png", "icon_iron.png", "icon_stone.png",
        "icon_wood.png", "nuclear_artillery.png", "rocket_launcher.png", "sniper.png",
        "tank.png", "tank2.png", "unit.png"]
};

export const images = {};
export const low32images = {};
export const buildingMaxLevels = {};

class ImageCache {
    constructor() {
        this.db = null;
        this.useIndexedDB = 'indexedDB' in window;
    }

    async init() {
        if (!this.useIndexedDB) return this;
        await new Promise((resolve) => {
            const request = indexedDB.open('ImageCache', 4);
            request.onerror = () => {
                this.useIndexedDB = false;
                resolve();
            };
            request.onsuccess = (event) => {
                this.db = event.target.result;
                resolve();
            };
            request.onupgradeneeded = (event) => {
                const db = event.target.result;
                if (!db.objectStoreNames.contains('images')) db.createObjectStore('images');
                if (!db.objectStoreNames.contains('low32images')) db.createObjectStore('low32images');
                if (!db.objectStoreNames.contains('metadata')) db.createObjectStore('metadata');
                if (db.objectStoreNames.contains('low8images')) db.deleteObjectStore('low8images');
            };
        });
        return this;
    }

    needsRefresh() {
        if (!this.useIndexedDB || !this.db) return Promise.resolve(true);
        return new Promise((resolve) => {
            const store = this.db.transaction(['metadata'], 'readonly').objectStore('metadata');
            const request = store.get('version');
            request.onsuccess = () => resolve(request.result !== images_path.version);
            request.onerror = () => resolve(true);
        });
    }

    clear() {
        if (!this.useIndexedDB || !this.db) return Promise.resolve();
        return new Promise((resolve) => {
            const transaction = this.db.transaction(['images', 'low32images', 'metadata'], 'readwrite');
            let completed = 0;
            const checkCompletion = () => {
                completed++;
                if (completed === 3) resolve();
            };
            for (const name of ['images', 'low32images', 'metadata']) {
                const request = transaction.objectStore(name).clear();
                request.onsuccess = checkCompletion;
                request.onerror = checkCompletion;
            }
        });
    }

    saveImage(storeName, key, blob) {
        if (!this.useIndexedDB || !this.db) return Promise.resolve();
        return new Promise((resolve) => {
            const request = this.db.transaction([storeName], 'readwrite').objectStore(storeName).put(blob, key);
            request.onsuccess = () => resolve();
            request.onerror = () => resolve();
        });
    }

    getImage(storeName, key) {
        if (!this.useIndexedDB || !this.db) return Promise.resolve(null);
        return new Promise((resolve) => {
            const request = this.db.transaction([storeName], 'readonly').objectStore(storeName).get(key);
            request.onsuccess = () => resolve(request.result);
            request.onerror = () => resolve(null);
        });
    }

    saveVersion() {
        if (!this.useIndexedDB || !this.db) return Promise.resolve();
        return new Promise((resolve) => {
            const request = this.db.transaction(['metadata'], 'readwrite').objectStore('metadata').put(images_path.version, 'version');
            request.onsuccess = () => resolve();
            request.onerror = () => resolve();
        });
    }
}

export const loadAllImages = async () => {
    let totalTasks = 0;
    let completedTasks = 0;
    let hasError = false;
    let finishLoading;
    const finished = new Promise(resolve => { finishLoading = resolve; });

    const indicator = document.createElement('div');
    indicator.id = 'loadingIndicator';
    indicator.innerHTML = `
        <div class="loading-container">
            <div class="loading-title">${window.i18n.t('game.resources_loading')}</div>
            <div class="loading-progress-container">
                <div class="loading-progress-bar">
                    <div class="loading-progress-fill"></div>
                </div>
                <div class="loading-progress-text">0%</div>
            </div>
            <div class="loading-details">${window.i18n.t('game.resources_preparing')}</div>
        </div>
    `;
    indicator.style.cssText = `
        position: fixed;
        top: 0;
        left: 0;
        width: 100%;
        height: 100%;
        background: rgba(0, 0, 0, 0.9);
        color: white;
        display: flex;
        justify-content: center;
        align-items: center;
        z-index: var(--z-loading);
    `;

    const style = document.createElement('style');
    style.textContent = `
        .loading-container { text-align: center; background: rgba(30, 30, 30, 0.95); padding: 30px; border-radius: 15px; min-width: 300px; max-width: 500px; }
        .loading-title { font-size: 24px; margin-bottom: 20px; color: #4ff757; }
        .loading-progress-container { margin: 20px 0; }
        .loading-progress-bar { width: 100%; height: 20px; background: rgba(255, 255, 255, 0.1); border-radius: 10px; overflow: hidden; margin-bottom: 10px; }
        .loading-progress-fill { height: 100%; background: #2979ff; border-radius: 10px; width: 0%; transition: width 0.3s ease; }
        .loading-progress-text { font-size: 16px; color: #bbbbbb; }
        .loading-details { font-size: 14px; color: #888; margin-top: 10px; min-height: 20px; }
    `;

    document.head.appendChild(style);
    document.body.appendChild(indicator);

    const fillEl = indicator.querySelector('.loading-progress-fill');
    const textEl = indicator.querySelector('.loading-progress-text');
    const detailsEl = indicator.querySelector('.loading-details');

    const updateProgress = (percentage, details = '') => {
        fillEl.style.width = percentage + '%';
        textEl.textContent = Math.round(percentage) + '%';
        if (details) detailsEl.textContent = details;
    };

    const removeIndicator = () => {
        indicator.remove();
        style.remove();
    };

    const cache = await new ImageCache().init();
    if (await cache.needsRefresh()) await cache.clear();

    for (const type in images_path.buildings) totalTasks += images_path.buildings[type].count;
    totalTasks = (totalTasks + images_path.other.length) * 2;

    if (totalTasks === 0) {
        removeIndicator();
        return;
    }

    const checkCompletion = () => {
        completedTasks++;
        updateProgress(
            (completedTasks / totalTasks) * 100,
            window.i18n.t('game.resources_progress', { done: completedTasks, total: totalTasks })
        );
        if (completedTasks >= totalTasks) {
            cache.saveVersion();
            setTimeout(() => {
                removeIndicator();
                if (hasError) showNotification(window.i18n.t('game.images_failed'), 'warning');
                finishLoading();
            }, 500);
        }
    };

    const loadImage = async (src, key) => {
        try {
            const cached = await cache.getImage('images', key);
            const cachedLow = await cache.getImage('low32images', key);

            if (cached && cachedLow) {
                const img = new Image();
                img.onload = () => {
                    images[key] = img;
                    checkCompletion();
                    const low = new Image();
                    low.onload = () => {
                        low32images[key] = low;
                        checkCompletion();
                    };
                    low.src = URL.createObjectURL(cachedLow);
                };
                img.src = URL.createObjectURL(cached);
                return;
            }

            const blob = await (await fetch(src)).blob();
            await cache.saveImage('images', key, blob);

            const img = new Image();
            img.onload = async () => {
                images[key] = img;
                checkCompletion();

                const low = await new Promise((resolve) => {
                    const canvas = document.createElement('canvas');
                    const ctx = canvas.getContext('2d');
                    let width = img.width;
                    let height = img.height;
                    if (width > height) {
                        if (width > 32) {
                            height = (height * 32) / width;
                            width = 32;
                        }
                    } else if (height > 32) {
                        width = (width * 32) / height;
                        height = 32;
                    }
                    canvas.width = Math.round(width);
                    canvas.height = Math.round(height);
                    ctx.drawImage(img, 0, 0, canvas.width, canvas.height);
                    canvas.toBlob((lowBlob) => {
                        const lowImage = new Image();
                        lowImage.onload = () => resolve(lowImage);
                        lowImage.onerror = () => resolve(img);
                        lowImage.src = URL.createObjectURL(lowBlob);
                    }, 'image/png');
                });

                low32images[key] = low;
                checkCompletion();

                const canvas128 = document.createElement('canvas');
                const ctx128 = canvas128.getContext('2d');
                canvas128.width = low.width;
                canvas128.height = low.height;
                ctx128.drawImage(low, 0, 0);
                canvas128.toBlob(async (blob128) => {
                    if (blob128) await cache.saveImage('low32images', key, blob128);
                });
            };
            img.onerror = () => {
                hasError = true;
                checkCompletion();
                checkCompletion();
            };
            img.src = URL.createObjectURL(blob);
        } catch (error) {
            console.warn(`Failed to load image: ${src}`, error);
            hasError = true;
            checkCompletion();
            checkCompletion();
        }
    };

    for (const type in images_path.buildings) {
        const { path, name, count } = images_path.buildings[type];
        buildingMaxLevels[type] = count;
        for (let i = 1; i <= count; i++) {
            loadImage(`res/images/cell/${path}${i}${name}`, `${type}${i}`);
        }
    }

    for (const name of images_path.other) {
        loadImage(`res/images/other/${name}`, name);
    }

    await finished;
};