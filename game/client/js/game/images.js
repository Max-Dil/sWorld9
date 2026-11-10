// client/js/game/images.js
let images_path = {
    version: "1.0",
    buildings: {
        logger: {path: "logger", name: ".png", count: 4},
        quarry: {path: "quarry", name: ".png", count: 4},
        metallurgical: {path: "metallurgical", name: ".png", count: 4},
        gold: {path: "gold", name: ".png", count: 4},
        capital: {path: "capital", name: ".png", count: 5},
        housing: {path: "housing", name: ".png", count: 4},
        bank: {path: "bank", name: ".png", count: 4},
        barracks: {path: "barracks", name: ".png", count: 4},
        fortress: {path: "fortress", name: ".png", count: 4},
        tank: {path: "tank", name: ".png", count: 4},
        warehouse: {path: "warehouse", name: ".png", count: 4},
        gunner: {path: "gunner", name: ".png", count: 4},
    },
    other: ["artillery.png","recruit.png","icon_gold.png","icon_iron.png","icon_stone.png",
    "icon_wood.png","nuclear_artillery.png","rocket_launcher.png","sniper.png",
    "tank.png","tank2.png","unit.png"]
};

export const images = {};
export const low32images = {};

const createLoadingIndicator = () => {
    const loadingIndicator = document.createElement('div');
    loadingIndicator.id = 'loadingIndicator';
    loadingIndicator.innerHTML = `
        <div class="loading-container">
            <div class="loading-title">Загрузка ресурсов...</div>
            <div class="loading-progress-container">
                <div class="loading-progress-bar">
                    <div class="loading-progress-fill"></div>
                </div>
                <div class="loading-progress-text">0%</div>
            </div>
            <div class="loading-details">Подготовка изображений...</div>
        </div>
    `;
    
    loadingIndicator.style.cssText = `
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
        z-index: 10000;
    `;
    
    const style = document.createElement('style');
    style.textContent = `
        .loading-container {
            text-align: center;
            background: rgba(30, 30, 30, 0.95);
            padding: 30px;
            border-radius: 15px;
            min-width: 300px;
            max-width: 500px;
        }

        .loading-title {
            font-size: 24px;
            margin-bottom: 20px;
            color: #4ff757;
        }

        .loading-progress-container {
            margin: 20px 0;
        }

        .loading-progress-bar {
            width: 100%;
            height: 20px;
            background: rgba(255, 255, 255, 0.1);
            border-radius: 10px;
            overflow: hidden;
            margin-bottom: 10px;
        }

        .loading-progress-fill {
            height: 100%;
            background: #2979ff;
            border-radius: 10px;
            width: 0%;
            transition: width 0.3s ease;
        }

        .loading-progress-text {
            font-size: 16px;
            color: #bbbbbb;
        }

        .loading-details {
            font-size: 14px;
            color: #888;
            margin-top: 10px;
            min-height: 20px;
        }
    `;
    
    document.head.appendChild(style);
    document.body.appendChild(loadingIndicator);
    
    return {
        updateProgress: (percentage, details = '') => {
            const fill = loadingIndicator.querySelector('.loading-progress-fill');
            const text = loadingIndicator.querySelector('.loading-progress-text');
            const detailsEl = loadingIndicator.querySelector('.loading-details');
            
            if (fill) fill.style.width = percentage + '%';
            if (text) text.textContent = Math.round(percentage) + '%';
            if (detailsEl && details) detailsEl.textContent = details;
        },
        remove: () => {
            loadingIndicator.remove();
            style.remove();
        }
    };
};

class ImageCache {
    constructor() {
        this.db = null;
        this.useIndexedDB = 'indexedDB' in window;
    }

    async init() {
        if (this.useIndexedDB) {
            await this.initIndexedDB();
        }
        return this;
    }

    initIndexedDB() {
        return new Promise((resolve) => {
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
                if (!db.objectStoreNames.contains('images')) {
                    db.createObjectStore('images');
                }
                if (!db.objectStoreNames.contains('low32images')) {
                    db.createObjectStore('low32images');
                }
                if (!db.objectStoreNames.contains('metadata')) {
                    db.createObjectStore('metadata');
                }
                if (db.objectStoreNames.contains('low8images')) {
                    db.deleteObjectStore('low8images');
                }
            };
        });
    }

    async needsRefresh() {
        if (!this.useIndexedDB || !this.db) return true;
        
        return new Promise((resolve) => {
            const transaction = this.db.transaction(['metadata'], 'readonly');
            const store = transaction.objectStore('metadata');
            const request = store.get('version');
            
            request.onsuccess = () => {
                const storedVersion = request.result;
                resolve(storedVersion !== images_path.version);
            };
            
            request.onerror = () => resolve(true);
        });
    }

    async clear() {
        if (this.useIndexedDB && this.db) {
            return new Promise((resolve) => {
                const transaction = this.db.transaction(['images', 'low32images', 'metadata'], 'readwrite');
                const imagesStore = transaction.objectStore('images');
                const low32Store = transaction.objectStore('low32images');
                const metadataStore = transaction.objectStore('metadata');
                
                let completed = 0;
                const checkCompletion = () => {
                    completed++;
                    if (completed === 3) resolve();
                };
                
                imagesStore.clear().onsuccess = checkCompletion;
                low32Store.clear().onsuccess = checkCompletion;
                metadataStore.clear().onsuccess = checkCompletion;
                
                imagesStore.clear().onerror = checkCompletion;
                low32Store.clear().onerror = checkCompletion;
                metadataStore.clear().onerror = checkCompletion;
            });
        }
    }

    async saveImage(storeName, key, blob) {
        if (this.useIndexedDB && this.db) {
            return new Promise((resolve) => {
                const transaction = this.db.transaction([storeName], 'readwrite');
                const store = transaction.objectStore(storeName);
                const request = store.put(blob, key);
                request.onsuccess = () => resolve();
                request.onerror = () => resolve();
            });
        }
    }

    async getImage(storeName, key) {
        if (this.useIndexedDB && this.db) {
            return new Promise((resolve) => {
                const transaction = this.db.transaction([storeName], 'readonly');
                const store = transaction.objectStore(storeName);
                const request = store.get(key);
                request.onsuccess = () => resolve(request.result);
                request.onerror = () => resolve(null);
            });
        }
        return null;
    }

    async saveVersion() {
        if (this.useIndexedDB && this.db) {
            return new Promise((resolve) => {
                const transaction = this.db.transaction(['metadata'], 'readwrite');
                const store = transaction.objectStore('metadata');
                const request = store.put(images_path.version, 'version');
                request.onsuccess = () => resolve();
                request.onerror = () => resolve();
            });
        }
    }
}

const createLowQualityImage = (img, maxSize) => {
    return new Promise((resolve) => {
        const canvas = document.createElement('canvas');
        const ctx = canvas.getContext('2d');

        let width = img.width;
        let height = img.height;
        
        if (width > height) {
            if (width > maxSize) {
                height = (height * maxSize) / width;
                width = maxSize;
            }
        } else {
            if (height > maxSize) {
                width = (width * maxSize) / height;
                height = maxSize;
            }
        }
        
        canvas.width = Math.round(width);
        canvas.height = Math.round(height);
        
        ctx.drawImage(img, 0, 0, canvas.width, canvas.height);
        
        canvas.toBlob((blob) => {
            const lowQualityImg = new Image();
            lowQualityImg.onload = () => resolve(lowQualityImg);
            lowQualityImg.onerror = () => resolve(img);
            lowQualityImg.src = URL.createObjectURL(blob);
        }, 'image/png');
    });
};

export const loadAllImages = () => {
    return new Promise(async (resolve, reject) => {
        let totalTasks = 0;
        let completedTasks = 0;
        let hasError = false;
        
        const loadingIndicator = createLoadingIndicator();
        const cache = await new ImageCache().init();

        if (await cache.needsRefresh()) {
            await cache.clear();
        }

        for (const type in images_path.buildings) {
            totalTasks += images_path.buildings[type].count;
        }
        totalTasks += images_path.other.length;

        totalTasks = totalTasks * 2;

        if (totalTasks === 0) {
            loadingIndicator.remove();
            resolve();
            return;
        }

        const updateProgress = () => {
            completedTasks++;
            const percentage = (completedTasks / totalTasks) * 100;
            loadingIndicator.updateProgress(
                percentage, 
                `Обработано ${completedTasks} из ${totalTasks}`
            );
        };

        const checkCompletion = () => {
            updateProgress();
            
            if (completedTasks >= totalTasks) {
                cache.saveVersion();
                setTimeout(() => {
                    loadingIndicator.remove();
                    images_path = undefined;
                    if (hasError) {
                        showNotification('Некоторые изображения не загрузились, возможны графические артефакты');
                    }
                    resolve();
                }, 500);
            }
        };

        const processHighQualityImage = async (img, key) => {
            try {
                const low32 = await createLowQualityImage(img, 32);
                low32images[key] = low32;
                checkCompletion();

                const canvas128 = document.createElement('canvas');
                const ctx128 = canvas128.getContext('2d');
                canvas128.width = low32.width;
                canvas128.height = low32.height;
                ctx128.drawImage(low32, 0, 0);
                
                canvas128.toBlob(async (blob128) => {
                    if (blob128) await cache.saveImage('low32images', key, blob128);
                });
            } catch (error) {
                console.warn(`Failed to create low32 version for ${key}:`, error);
                hasError = true;
                checkCompletion();
            }
        };

        const loadImage = async (src, key) => {
            try {
                const cached = await cache.getImage('images', key);
                const cached128 = await cache.getImage('low32images', key);
                
                if (cached && cached128) {
                    const img = new Image();
                    img.onload = () => {
                        images[key] = img;
                        checkCompletion();
                        
                        const low32 = new Image();
                        low32.onload = () => {
                            low32images[key] = low32;
                            checkCompletion();
                        };
                        low32.src = URL.createObjectURL(cached128);
                    };
                    img.src = URL.createObjectURL(cached);
                } else {
                    const response = await fetch(src);
                    const blob = await response.blob();
                    
                    await cache.saveImage('images', key, blob);
                    
                    const img = new Image();
                    img.onload = async () => {
                        images[key] = img;
                        checkCompletion();
                        await processHighQualityImage(img, key);
                    };
                    img.onerror = () => {
                        hasError = true;
                        checkCompletion();
                        checkCompletion();
                    };
                    img.src = URL.createObjectURL(blob);
                }
            } catch (error) {
                console.warn(`Failed to load image: ${src}`, error);
                hasError = true;
                checkCompletion();
                checkCompletion();
            }
        };

        for (const type in images_path.buildings) {
            const { path, name, count } = images_path.buildings[type];
            for (let i = 1; i <= count; i++) {
                const key = `${type}${i}`;
                const src = `res/images/cell/${path}${i}${name}`;
                loadImage(src, key);
            }
        }

        for (const name of images_path.other) {
            const key = name;
            const src = `res/images/other/${name}`;
            loadImage(src, key);
        }
    });
};