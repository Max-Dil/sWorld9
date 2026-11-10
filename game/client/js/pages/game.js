// client/js/pages/game.js
import {
    sendAsyncMessage,
    sendCallbackMessage,
    sendMessage,
    connectWebSocket
} from "/js/game/websockets.js";
import Particles from '/js/game/particles.js';
import {
    PIXEL_SIZE,
    CAMERA_SPEED,
    TAP_THRESHOLD,
    CHUNK_SIZE
} from '/js/game/config.js';
import { images, low32images, loadAllImages } from '/js/game/images.js';
import { createEmojiSprites } from '/js/game/emojiSprites.js';

document.addEventListener('DOMContentLoaded', (async function () {
    function sanitizeAndDisplay(text) {
        return text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
    }

    function getChunkBounds(chunkKey) {
        const [chunkX, chunkY] = chunkKey.split(',').map(Number);
        return {
            xMin: chunkX * CHUNK_SIZE, xMax: (chunkX + 1) * CHUNK_SIZE - 1,
            yMin: chunkY * CHUNK_SIZE, yMax: (chunkY + 1) * CHUNK_SIZE - 1
        };
    }

    const audioCache = new Map();
    const playSound = function (soundFile, volume = 0.6) {
        if (!gameSettings.soundEnabled) return;
        if (!audioCache.has(soundFile)) {
            const audio = new Audio();
            audio.preload = 'auto';
            audio.src = soundFile;
            audioCache.set(soundFile, audio);
        }

        const audio = audioCache.get(soundFile);
        audio.volume = Math.max(0, Math.min(volume, 1));
        audio.currentTime = 0;

        audio.play().catch(error => {
            console.error('Ошибка воспроизведения:', error);
        });
    }

    const getVolumeByDistance = function (attackX, attackY, camera) {
        const attackWorldX = attackX * PIXEL_SIZE;
        const attackWorldY = attackY * PIXEL_SIZE;
        const cameraWorldX = camera.x;
        const cameraWorldY = camera.y;
        const distance = Math.hypot(
            attackWorldX - cameraWorldX,
            attackWorldY - cameraWorldY
        );
        const maxHearingDistance = 1000;
        const normalizedDistance = Math.min(1, maxHearingDistance / distance);
        const volume = Math.max(0.1, 1 - normalizedDistance * normalizedDistance);
        return volume;
    }

    const canvas = document.getElementById('game');
    const ctx = canvas.getContext('2d');

    ctx.imageSmoothingEnabled = false;
    ctx.mozImageSmoothingEnabled = false;
    ctx.webkitImageSmoothingEnabled = false;
    ctx.msImageSmoothingEnabled = false;

    const resizeCanvas = function () {
        const wrapper = canvas.parentElement;

        const displayWidth = Math.floor(wrapper.clientWidth);
        const displayHeight = Math.floor(wrapper.clientHeight);

        if (canvas.width !== displayWidth || canvas.height !== displayHeight) {
            canvas.width = displayWidth;
            canvas.height = displayHeight;

            ctx.imageSmoothingEnabled = false;
            ctx.mozImageSmoothingEnabled = false;
            ctx.webkitImageSmoothingEnabled = false;

            sendCameraUpdate();
            renderCache.needsRedraw = true;
        }
    }

    let renderCache = {
        cameraX: null,
        cameraY: null,
        cameraScale: null,
        needsRedraw: true
    };

    let camera = {
        x: 0,
        y: 0,
        scale: 3,
    };

    let keys = {
        ArrowLeft: false, ArrowRight: false, ArrowUp: false, ArrowDown: false,
        // KeyA: false, KeyD: false, KeyW: false, KeyS: false
    };

    let emojiSprites = {};

    const grid = { _rowCounts: {} };
    let userData = {};
    let selectUnit = null;

    let states = {};

    function addCell(x, y, cellData) {
        if (!grid[y]) {
            grid[y] = {};
            grid._rowCounts[y] = 0;
        }
        if (!grid[y][x]) {
            grid._rowCounts[y]++;
        }
        grid[y][x] = cellData;
    }

    function deleteCell(x, y) {
        if (grid[y] && grid[y][x]) {
            delete grid[y][x];
            grid._rowCounts[y]--;
            if (grid._rowCounts[y] === 0) {
                delete grid[y];
                delete grid._rowCounts[y];
            }
        }
    }

    function updateHudCoords() {
        const hudCoords = document.getElementById('hud-coords');
        if (!hudCoords) return;
        const centerScreenX = canvas.width / 2;
        const centerScreenY = canvas.height / 2;
        const worldX = Math.floor((centerScreenX - camera.x) / camera.scale / PIXEL_SIZE);
        const worldY = Math.floor((centerScreenY - camera.y) / camera.scale / PIXEL_SIZE);
        const zoomPercent = Math.round(camera.scale * 100);
        hudCoords.textContent = `${worldX}, ${worldY}  |  ${zoomPercent}%`;
    }

    let lastCameraUpdate = 0;
    const sendCameraUpdate = () => {
        const now = Date.now();
        if (now - lastCameraUpdate < 300) return;
        updateHudCoords();
        lastCameraUpdate = now;
        sendMessage("user_camera", {
            width: canvas.width,
            height: canvas.height,
            scale: camera.scale,
            x: Math.ceil(camera.x),
            y: Math.ceil(camera.y)
        });
    };

    (function () {
        let tapStartX = 0;
        let tapStartY = 0;
        let isDragging = false;
        let startX, startY, startCameraX, startCameraY;
        let longPressTimeout = null;

        let isPinching = false;
        let initialPinchDistance = 0;
        let initialScale = 1;

        const startDrag = (x, y) => {
            isDragging = true;
            startX = x;
            startY = y;
            startCameraX = camera.x;
            startCameraY = camera.y;
        };

        const moveDrag = async (x, y) => {
            if (!isDragging) return;

            const dx = (x - startX) / 1;
            const dy = (y - startY) / 1;
            camera.x = startCameraX + dx;
            camera.y = startCameraY + dy;

            clearTimeout(longPressTimeout);
            longPressTimeout = null;
            sendCameraUpdate();
        };

        const endDrag = () => {
            isDragging = false;
        };

        const getPixelCoords = function (clientX, clientY) {
            const rect = canvas.getBoundingClientRect();
            if (!rect) {
                return {
                    pixelX: NaN,
                    pixelY: NaN
                };
            }
            const canvasX = (clientX - rect.left - camera.x) / camera.scale;
            const canvasY = (clientY - rect.top - camera.y) / camera.scale;
            const pixelX = Math.floor(canvasX / PIXEL_SIZE);
            const pixelY = Math.floor(canvasY / PIXEL_SIZE);
            return {
                pixelX,
                pixelY
            };
        }

        const handleTap = async (clientX, clientY) => {
            const { pixelX, pixelY } = getPixelCoords(clientX, clientY);

            const cell = grid[pixelY]?.[pixelX];
        };
        const handlePress = function (clientX, clientY) {
            const { pixelX, pixelY } = getPixelCoords(clientX, clientY);

            const cell = grid[pixelY]?.[pixelX];

            if (cell) {

            }
        }

        canvas.addEventListener('mousedown', (e) => {
            tapStartX = e.clientX;
            tapStartY = e.clientY;
            startDrag(e.clientX, e.clientY);

            handlePress(e.clientX, e.clientY);
        });
        canvas.addEventListener('mousemove', async (e) => {
            if (isDragging) {
                await moveDrag(e.clientX, e.clientY);
            }
        });
        canvas.addEventListener('mouseup', (e) => {
            const dx = Math.abs(e.clientX - tapStartX);
            const dy = Math.abs(e.clientY - tapStartY);

            if (dx < TAP_THRESHOLD && dy < TAP_THRESHOLD) {
                handleTap(e.clientX, e.clientY);
            }

            clearTimeout(longPressTimeout);
            longPressTimeout = null;
            endDrag();
        });
        canvas.addEventListener('mouseleave', () => {
            clearTimeout(longPressTimeout);
            longPressTimeout = null;
            endDrag();
        });

        canvas.addEventListener('touchstart', (e) => {
            e.preventDefault();
            if (e.touches.length === 1) {
                const touch = e.touches[0];
                tapStartX = touch.clientX;
                tapStartY = touch.clientY;
                startDrag(touch.clientX, touch.clientY);

                handlePress(touch.clientX, touch.clientY);
            } else if (e.touches.length === 2) {
                isDragging = false;
                isPinching = true;
                const touch1 = e.touches[0];
                const touch2 = e.touches[1];

                initialPinchDistance = Math.hypot(touch1.clientX - touch2.clientX, touch1.clientY - touch2.clientY);
                initialScale = camera.scale;

                startX = (touch1.clientX + touch2.clientX) / 2;
                startY = (touch1.clientY + touch2.clientY) / 2;
                startCameraX = camera.x;
                startCameraY = camera.y;
            }
        });
        canvas.addEventListener('touchmove', async (e) => {
            e.preventDefault();

            if (e.touches.length === 1 && isDragging) {
                const touch = e.touches[0];
                await moveDrag(touch.clientX, touch.clientY);
                sendCameraUpdate();
            } else if (e.touches.length === 2 && isPinching) {
                clearTimeout(longPressTimeout);
                longPressTimeout = null;
                const touch1 = e.touches[0];
                const touch2 = e.touches[1];

                const currentCenterX = (touch1.clientX + touch2.clientX) / 2;
                const currentCenterY = (touch1.clientY + touch2.clientY) / 2;

                const centerDx = currentCenterX - startX;
                const centerDy = currentCenterY - startY;

                camera.x = startCameraX + centerDx;
                camera.y = startCameraY + centerDy;

                const currentDistance = Math.hypot(touch1.clientX - touch2.clientX, touch1.clientY - touch2.clientY);
                const scaleFactor = currentDistance / initialPinchDistance;
                const newScale = Math.max(0.2, Math.min(initialScale * scaleFactor, 10));

                const rect = canvas.getBoundingClientRect();
                const worldXBefore = (currentCenterX - rect.left - camera.x) / camera.scale;
                const worldYBefore = (currentCenterY - rect.top - camera.y) / camera.scale;

                const worldXAfter = (currentCenterX - rect.left - camera.x) / newScale;
                const worldYAfter = (currentCenterY - rect.top - camera.y) / newScale;

                camera.x += (worldXAfter - worldXBefore) * newScale;
                camera.y += (worldYAfter - worldYBefore) * newScale;
                camera.scale = newScale;

                startX = currentCenterX;
                startY = currentCenterY;
                startCameraX = camera.x;
                startCameraY = camera.y;
                initialPinchDistance = currentDistance;
                initialScale = camera.scale;

                sendCameraUpdate();
            }
        });
        canvas.addEventListener('touchend', (e) => {
            e.preventDefault();
            if (e.changedTouches.length === 1 && !isPinching) {
                const touch = e.changedTouches[0];
                const dx = Math.abs(touch.clientX - tapStartX);
                const dy = Math.abs(touch.clientY - tapStartY);

                if (dx < TAP_THRESHOLD && dy < TAP_THRESHOLD) {
                    handleTap(touch.clientX, touch.clientY);
                }
            }

            clearTimeout(longPressTimeout);
            longPressTimeout = null;

            if (e.touches.length < 2) {
                isPinching = false;
            }
            if (e.touches.length === 0) {
                endDrag();
            }
        });
        canvas.addEventListener('touchcancel', (e) => {
            clearTimeout(longPressTimeout);
            longPressTimeout = null;
            isPinching = false;
            endDrag();
        });

        window.addEventListener('keydown', (e) => {
            if (keys.hasOwnProperty(e.code)) {
                e.preventDefault();
                keys[e.code] = true;
            }
        });
        window.addEventListener('keyup', (e) => {
            if (keys.hasOwnProperty(e.code)) {
                e.preventDefault();
                keys[e.code] = false;
            }
        });

        canvas.addEventListener('wheel', async (e) => {
            if (isDragging) return;
            e.preventDefault();

            const rect = canvas.getBoundingClientRect();
            const mouseX = e.clientX - rect.left;
            const mouseY = e.clientY - rect.top;

            const worldXBefore = (mouseX - camera.x) / camera.scale;
            const worldYBefore = (mouseY - camera.y) / camera.scale;

            const zoomSpeed = 0.1;
            const zoomFactor = e.deltaY < 0 ? (1 + zoomSpeed) : (1 - zoomSpeed);
            const newScale = Math.max(0.2, Math.min(camera.scale * zoomFactor, 10));

            const worldXAfter = (mouseX - camera.x) / newScale;
            const worldYAfter = (mouseY - camera.y) / newScale;

            camera.x += (worldXAfter - worldXBefore) * newScale;
            camera.y += (worldYAfter - worldYBefore) * newScale;
            camera.scale = newScale;

            sendCameraUpdate();
        });
    })();

    try {
        const currentToken = localStorage.getItem('authToken') || sessionStorage.getItem('authToken');
        if (!currentToken) {
            window.location.href = 'index.html';
            return;
        }
        await connectWebSocket(function (data) {
            switch (data.type) {
                case "user_get_data":
                    if (!data.data) {
                        sendCallbackMessage("user_get_data", function (err, data) {
                            if (!err) {
                                if (data.data) {
                                    userData = data.data;
                                    updateStats(userData, states);
                                }
                            } else {
                                showNotification(String(err?.message || err || 'Неизвестная ошибка'), "error");
                            }
                        });
                    } else {
                        userData = data.data;
                        updateStats(userData, states);
                    }
                    break;

                case "chunks_update": {
                    const chunksData = data.data;
                    for (let i = 0; i < chunksData.length; i++) {
                        const chunkCells = chunksData[i];
                        for (let j = 0; j < chunkCells.length; j++) {
                            const cell = chunkCells[j];
                            addCell(cell.x, cell.y, cell);
                        }
                    }
                    renderCache.needsRedraw = true;
                    break;
                }

                case "cells_update": {
                    const items = data.data;
                    for (let i = 0, len = items.length; i < len; i++) {
                        const cell = items[i];
                        addCell(cell.x, cell.y, cell);
                    }
                    renderCache.needsRedraw = true;
                    break;
                }

                case "cell_update": {
                    const cell = data.data;
                    addCell(cell.x, cell.y, cell);
                    renderCache.needsRedraw = true;
                    break;
                }

                case "chunks_remove": {
                    const removeKeys = data.data;
                    for (let i = 0; i < removeKeys.length; i++) {
                        const bounds = getChunkBounds(removeKeys[i]);
                        for (let y = bounds.yMin; y <= bounds.yMax; y++) {
                            if (!grid[y]) continue;
                            for (let x = bounds.xMin; x <= bounds.xMax; x++) {
                                if (grid[y] && grid[y][x]) deleteCell(x, y);
                            }
                        }
                    }
                    renderCache.needsRedraw = true;
                    break;
                }

                case "cells_remove": {
                    const keys = data.data;
                    for (let i = 0, len = keys.length; i < len; i++) {
                        const position = keys[i];
                        deleteCell(position[1], position[2]);
                    }
                    renderCache.needsRedraw = true;
                    break;
                }

                case "cell_remove": {
                    const position = data.data;
                    deleteCell(position[0], position[1]);
                    renderCache.needsRedraw = true;
                    break;
                }

                default:
                    console.log("Unhandled message:", data, "Request ID:", data.request_id || "N/A");
                    break;
            }
        }, currentToken);
    } catch (error) {
        console.error("Failed to connect WebSocket:", error);
    }

    const startGame = async function () {
        const overlay = document.createElement('div');
        overlay.id = 'searching-overlay';
        overlay.innerHTML = `
        <div style="
            position: fixed;
            top: 0;
            left: 0;
            width: 100%;
            height: 100%;
            background: rgba(0, 0, 0, 0.8);
            z-index: 9999;
            display: flex;
            justify-content: center;
            align-items: center;
            flex-direction: column;
            color: white;
            font-family: Arial, sans-serif;
        ">
            <div id="loading-status" style="
                font-size: 24px;
                margin-bottom: 20px;
                text-align: center;
            ">${i18n.t('game.loading')}</div>
            <div style="
                width: 40px;
                height: 40px;
                border: 4px solid #fff;
                border-top: 4px solid transparent;
                border-radius: 50%;
                animation: spin 1s linear infinite;
            "></div>
        </div>
        <style>
            @keyframes spin {
                0% { transform: rotate(0deg); }
                100% { transform: rotate(360deg); }
            }
        </style>
        `;
        document.body.appendChild(overlay);

        const updateStatus = (text) => {
            const statusEl = document.getElementById('loading-status');
            if (statusEl) statusEl.textContent = text;
        };
        
        updateStatus('Загрузка изображений...');
        await loadAllImages();
        emojiSprites = createEmojiSprites(PIXEL_SIZE);

        updateStatus('Инициализация частиц...');
        Particles.init(PIXEL_SIZE);

        updateStatus('Загрузка данных пользователя...');
        userData = (await sendAsyncMessage("user_get_data")).data;
        console.log(userData);

        updateStatus('Загрузка данных игры...');
        states = (await sendAsyncMessage("default_states")).data;
        console.log("states", states);

        let capitalX = userData ? userData.capital_X : undefined;
        let capitalY = userData ? userData.capital_Y : undefined;

        if (typeof capitalX !== 'number' || typeof capitalY !== 'number') {
            updateStatus('Поиск места для спавна...');
            const spawnResponse = await sendAsyncMessage("user_spawn", {
                language: (i18n && i18n.language) || navigator.language,
            });
            if (
                spawnResponse &&
                spawnResponse.data &&
                typeof spawnResponse.data.x === 'number' &&
                typeof spawnResponse.data.y === 'number'
            ) {
                capitalX = spawnResponse.data.x;
                capitalY = spawnResponse.data.y;
                if (userData) {
                    userData.capitalX = capitalX;
                    userData.capitalY = capitalY;
                }
            } else {
                console.error("Не удалось выполнить спавн пользователя:", spawnResponse);
            }
        }
        updateStatus('Перенос к столице...');

        overlay.remove();

        window.addEventListener('resize', resizeCanvas);
        resizeCanvas();
    };
    await startGame();

    (function () {
        let then = performance.now();
        let frameCount = 0;
        let fpsUpdateTime = then;
        const fpsCounter = document.getElementById('fps-counter');
        const fpsInterval = 1000 / 60;

        const update = async function (timestamp) {
            const now = performance.now();
            const elapsed = now - then;

            if (now - fpsUpdateTime >= 1000) {
                const currentFPS = Math.round((frameCount * 1000) / (now - fpsUpdateTime));
                if (fpsCounter) {
                    fpsCounter.textContent = currentFPS;
                    if (currentFPS >= 55) fpsCounter.style.color = '#4CAF50';
                    else if (currentFPS >= 30) fpsCounter.style.color = '#FFC107';
                    else fpsCounter.style.color = '#F44336';
                }
                fpsUpdateTime = now;
                frameCount = 0;
            }
            frameCount++;

            if (elapsed > fpsInterval) {
                then = now - (elapsed % fpsInterval);
                if (keys.ArrowLeft || keys.KeyA) camera.x += CAMERA_SPEED;
                if (keys.ArrowRight || keys.KeyD) camera.x -= CAMERA_SPEED;
                if (keys.ArrowUp || keys.KeyW) camera.y += CAMERA_SPEED;
                if (keys.ArrowDown || keys.KeyS) camera.y -= CAMERA_SPEED;

                if (keys.ArrowLeft || keys.KeyA || keys.ArrowRight || keys.KeyD ||
                    keys.ArrowUp || keys.KeyW || keys.ArrowDown || keys.KeyS) {
                    sendCameraUpdate();
                }

                const cameraChanged =
                    camera.x !== renderCache.cameraX ||
                    camera.y !== renderCache.cameraY ||
                    Math.abs(camera.scale - (renderCache.cameraScale || 1)) > 0.10;

                if (cameraChanged || renderCache.needsRedraw) {
                    renderCache.cameraX = camera.x;
                    renderCache.cameraY = camera.y;
                    renderCache.cameraScale = camera.scale;
                    renderCache.needsRedraw = false;

                    ctx.clearRect(0, 0, canvas.width, canvas.height);
                    ctx.save();
                    ctx.translate(camera.x, camera.y);
                    ctx.scale(camera.scale, camera.scale);

                    const topLeftX = -camera.x / camera.scale;
                    const topLeftY = -camera.y / camera.scale;
                    const bottomRightX = (canvas.width - camera.x) / camera.scale;
                    const bottomRightY = (canvas.height - camera.y) / camera.scale;

                    const minPixelX = Math.floor(topLeftX / PIXEL_SIZE);
                    const minPixelY = Math.floor(topLeftY / PIXEL_SIZE);
                    const maxPixelX = Math.ceil(bottomRightX / PIXEL_SIZE);
                    const maxPixelY = Math.ceil(bottomRightY / PIXEL_SIZE);

                    Particles.updateAndDrawAll(ctx);

                    ctx.restore();
                }
                if (Particles.explosions.length > 0) {
                    renderCache.needsRedraw = true;
                }
            }

            requestAnimationFrame(update);
        };
        requestAnimationFrame(update);
    })();
}));