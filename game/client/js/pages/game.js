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
    CHUNK_SIZE,
    CELL_ENERGY_COST
} from '/js/game/config.js';
import { images, low32images, loadAllImages } from '/js/game/images.js';
import { createEmojiSprites } from '/js/game/emojiSprites.js';
import { showNotification } from '/js/game/notifications.js';
import { dialogs, replaceNativeDialogs } from '/js/game/dialogs.js';

replaceNativeDialogs();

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

    const gameSettings = {
        fps: 60,
        sound: true,
        graphics: 'vector',
    };

    const audioCache = new Map();
    const playSound = function (soundFile, volume = 0.6) {
        if (!gameSettings.sound) return;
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
            console.error('Playback error:', error);
        });
    }

    const getVolumeByDistance = function (attackX, attackY, camera) {
        const attackWorldX = attackX * PIXEL_SIZE;
        const attackWorldY = attackY * PIXEL_SIZE;
        const cameraWorldX = camera.x;
        const cameraWorldY = camera.y;
        const distance = Math.max(1, Math.hypot(
            attackWorldX - cameraWorldX,
            attackWorldY - cameraWorldY
        ));
        const maxHearingDistance = 1000;
        const normalizedDistance = Math.min(1, maxHearingDistance / distance);
        const volume = Math.max(0.1, 1 - normalizedDistance * normalizedDistance);
        return volume;
    }

    const getUnitStat = function (armyType) {
        const collection = states?.unit?.stat;
        if (!collection) return null;
        if (collection instanceof Map) return collection.get(armyType) || null;
        return collection?.[armyType] || null;
    }

    const spawnAttackEffect = function (x, y, tx, ty, unitName, volume) {
        switch (unitName) {
            case 'unit':
                Particles.createParticles(x, y, undefined, 'yellow', 1, 'bullet', tx, ty);
                Particles.createParticles(tx, ty, undefined, 'orange', 8);
                playSound('sounds/unit.mp3', volume);
                break;
            case 'tank':
                Particles.createParticles(x, y, 10, 'green', 1, 'bullet', tx, ty);
                Particles.createParticles(tx, ty, undefined, 'orange', 10);
                playSound('sounds/tank.mp3', volume);
                break;
            case 'artillery':
                Particles.createParticles(x, y, 10, 'green', 1, 'bullet', tx, ty);
                Particles.createParticles(tx, ty, undefined, 'red', 20);
                playSound('sounds/artillery.mp3', volume);
                break;
            case 'nuclear_artillery':
                Particles.createParticles(x, y, 15, 'red', 1, 'bullet', tx, ty);
                Particles.createParticles(tx, ty, undefined, 'red', 30);
                playSound('sounds/nuclear.mp3', volume);
                break;
            default:
                Particles.createParticles(x, y, undefined, 'yellow', 1, 'bullet', tx, ty);
                Particles.createParticles(tx, ty, undefined, 'orange', 8);
                playSound('sounds/unit.mp3', volume);
                break;
        }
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

        const handleTap = async function (clientX, clientY) {
            const hasKey = (list, x, y) => {
                for (let i = 0; i < list.length; i += 2) {
                    if (list[i] === x && list[i + 1] === y) return true;
                }
                return false;
            };

            const { pixelX, pixelY } = getPixelCoords(clientX, clientY);

            const cell = grid[pixelY]?.[pixelX];

            if (cell) {
                if (selectUnit && hasKey(selectUnit.moves, pixelX, pixelY)) {
                    const sx = selectUnit.x;
                    const sy = selectUnit.y;
                    selectUnit = null;
                    renderCache.needsRedraw = true;
                    sendCallbackMessage("grid_unit_move", function (err) {
                        if (err) {
                            showNotification(err?.message || i18n.t('unit.move_failed'), "error");
                            return;
                        }
                        showNotification(i18n.t('unit.move_success'), "success");
                    }, { x: sx, y: sy, tx: pixelX, ty: pixelY });
                    return;
                }

                if (selectUnit && selectUnit.x === pixelX && selectUnit.y === pixelY) {
                    selectUnit = null;
                    renderCache.needsRedraw = true;
                    console.log("menu");
                    return;
                }

                if (selectUnit && hasKey(selectUnit.attacks, pixelX, pixelY)) {
                    const sx = selectUnit.x;
                    const sy = selectUnit.y;
                    selectUnit = null;
                    renderCache.needsRedraw = true;
                    sendCallbackMessage("grid_unit_attack", function (err) {
                        if (err) {
                            showNotification(err?.message || i18n.t('unit.attack_failed'), "error");
                            return;
                        }
                        showNotification(i18n.t('unit.attack_success'), "success");
                    }, { x: sx, y: sy, tx: pixelX, ty: pixelY });
                    return;
                }

                if (cell.army_id === userData.id && cell.army_count > 0) {
                    const nowSec = Date.now() / 1000;
                    if ((typeof cell.unit_timer === 'number' && cell.unit_timer > nowSec) || cell.unit_sleep > 0) {
                        selectUnit = null;
                        renderCache.needsRedraw = true;
                        console.log("menu");
                        return;
                    }

                    const armyType = cell.army_type;
                    if (typeof armyType !== 'number') {
                        selectUnit = null;
                        renderCache.needsRedraw = true;
                        console.log("menu");
                        return;
                    }

                    const unitStat = getUnitStat(armyType);
                    const moveRange = unitStat && Number(unitStat.move) ? Number(unitStat.move) : 0;
                    const attackRange = unitStat && Number(unitStat.distance) ? Number(unitStat.distance) : 0;
                    const moves = [];
                    const attacks = [];
                    const myId = userData.id;

                    for (let dy = -moveRange; dy <= moveRange; dy++) {
                        for (let dx = -moveRange; dx <= moveRange; dx++) {
                            if (dx === 0 && dy === 0) continue;
                            const tx = pixelX + dx;
                            const ty = pixelY + dy;
                            const target = grid[ty]?.[tx];
                            if (!target) continue;

                            const hasArmy = typeof target.army_type === 'number' && target.army_type > 0
                                && typeof target.army_count === 'number' && target.army_count > 0;

                            if (hasArmy) {
                                if (target.army_id === myId && target.army_type === armyType) {
                                    moves.push(tx, ty);
                                }
                            } else if (target.user_id === myId || target.invader_id === myId) {
                                moves.push(tx, ty);
                            }
                        }
                    }

                    for (let dy = -attackRange; dy <= attackRange; dy++) {
                        for (let dx = -attackRange; dx <= attackRange; dx++) {
                            if (dx === 0 && dy === 0) continue;
                            const tx = pixelX + dx;
                            const ty = pixelY + dy;
                            const target = grid[ty]?.[tx];
                            if (target && target.user_id != null && target.user_id !== myId) {
                                attacks.push(tx, ty);
                            }
                        }
                    }

                    selectUnit = {
                        x: pixelX,
                        y: pixelY,
                        moves,
                        attacks,
                    };
                    renderCache.needsRedraw = true;
                    return;
                }

                selectUnit = null;
                renderCache.needsRedraw = true;
                console.log("menu");
                return;
            }

            const directions = [
                { dx: 1, dy: 0 },
                { dx: -1, dy: 0 },
                { dx: 0, dy: 1 },
                { dx: 0, dy: -1 },
            ];

            let isAdjacentToPlayer = false;
            for (const dir of directions) {
                const neighbor = grid[pixelY + dir.dy]?.[pixelX + dir.dx];
                if (neighbor && neighbor.user_id === userData.id) {
                    isAdjacentToPlayer = true;
                    break;
                }
            }

            if (!isAdjacentToPlayer) return;

            sendCallbackMessage("grid_cell_price", async function (costErr, costData) {
                if (costErr) {
                    showNotification(costErr?.message || i18n.t('grid.price_failed'), "error");
                    return;
                }

                const price = costData.data;
                const rows = [
                    { label: i18n.t('grid.buy_price'), value: Number(price.current_price).toFixed(2), accent: true },
                    { label: i18n.t('grid.buy_energy'), value: CELL_ENERGY_COST, accent: true },
                    { label: i18n.t('grid.buy_next_price'), value: Number(price.price).toFixed(2) },
                ];
                if (typeof userData?.money === 'number') {
                    rows.push({ label: i18n.t('grid.buy_balance'), value: Number(userData.money).toFixed(2) });
                }
                if (typeof userData?.energy === 'number') {
                    rows.push({ label: i18n.t('grid.buy_energy_balance'), value: userData.energy });
                }

                const confirmed = await dialogs.confirm({
                    title: i18n.t('grid.buy_title'),
                    message: i18n.t('grid.buy_message', { x: pixelX, y: pixelY }),
                    rows,
                    tone: 'info',
                    confirmText: i18n.t('grid.buy_action'),
                });
                if (!confirmed) return;

                sendCallbackMessage("grid_cell_buy", function (buyErr) {
                    if (buyErr) {
                        showNotification(buyErr?.message || i18n.t('grid.buy_error'), "error");
                        return;
                    }
                    showNotification(i18n.t('grid.buy_success'), 'success');
                    sendMessage("user_get_data");
                }, { x: pixelX, y: pixelY });
            }, { x: pixelX, y: pixelY });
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
                                showNotification(String(err?.message || i18n.t('game.unknown_error')), "error");
                            }
                        });
                    } else {
                        userData = data.data;
                        // updateStats(userData, states);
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

                case "cell_attack": {
                    const attackData = data.data;
                    const volume = getVolumeByDistance(attackData.tx, attackData.ty, camera);
                    spawnAttackEffect(attackData.x, attackData.y, attackData.tx, attackData.ty, attackData.unit_name, volume);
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

        updateStatus(i18n.t('game.loading_images'));
        await loadAllImages();
        emojiSprites = createEmojiSprites(PIXEL_SIZE);

        updateStatus(i18n.t('game.loading_particles'));
        Particles.init(PIXEL_SIZE);

        updateStatus(i18n.t('game.loading_user'));
        userData = (await sendAsyncMessage("user_get_data")).data;
        console.log(userData);

        updateStatus(i18n.t('game.loading_game'));
        states = (await sendAsyncMessage("default_states")).data;
        console.log("states", states);

        let capitalX = userData ? userData.capital_X : undefined;
        let capitalY = userData ? userData.capital_Y : undefined;

        if (typeof capitalX !== 'number' || typeof capitalY !== 'number') {
            updateStatus(i18n.t('game.loading_spawn'));
            const spawnResponse = await sendAsyncMessage("user_spawn", {
                language: i18n.lang,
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
                console.error("Failed to spawn user:", spawnResponse);
            }
        }
        updateStatus(i18n.t('game.loading_capital'));

        overlay.remove();

        showNotification(i18n.t('game.welcome'));

        window.addEventListener('resize', resizeCanvas);
        resizeCanvas();
    };
    await startGame();

    function getImageSource() {
        return gameSettings.graphics === 'pixel' ? low32images : images;
    }

    function clearImageCaches() {
        MapRenderer.clearCaches();
    }

    const MapRenderer = (function () {
        'use strict';

        const CFG = {
            NEUTRAL_COLOR: '#555',
            COARSE_THRESHOLD: 1.15,
            COARSE_STEP_FACTOR: 0.58,
            DETAIL_THRESHOLD: 1,
            OUTLINE_PAD: 24,
            HIDE_DEFAULT_DEFENSE: false
        };

        const SEL_COLORS = {
            attack: 'rgba(255, 0, 0, 0.7)',
            move: 'rgba(0, 0, 255, 0.7)',
            selected: 'rgba(0, 255, 255, 0.8)',
            own: 'rgba(255, 255, 0, 0.6)'
        };

        const unitImages = new Map();
        const buildImages = new Map();
        const outlineCache = new WeakMap();
        const numStrings = [];
        const timeStrings = new Map();
        const cityNames = new Map();

        function numStr(n) {
            return numStrings[n] || (numStrings[n] = String(n));
        }

        function cityName(raw) {
            let s = cityNames.get(raw);
            if (s === undefined) {
                if (cityNames.size > 500) cityNames.clear();
                s = sanitizeAndDisplay(String(raw));
                cityNames.set(raw, s);
            }
            return s;
        }

        function minutesStr(m) {
            let s = timeStrings.get(m);
            if (s === undefined) {
                const h = (m / 60) | 0;
                s = h > 0 ? i18n.t('game.time_hours_minutes', { h, m: m % 60 }) : i18n.t('game.time_minutes', { m });
                timeStrings.set(m, s);
            }
            return s;
        }

        function clearCaches() {
            unitImages.clear();
            buildImages.clear();
            timeStrings.clear();
            cityNames.clear();
            renderCache.needsRedraw = true;
        }

        function getStateValue(collection, key) {
            return collection instanceof Map ? collection.get(key) : collection?.[key];
        }

        function getUnitImage(type) {
            if (type == null || !states.unit?.id_type) return null;
            let img = unitImages.get(type);
            if (img !== undefined) return img;
            const name = getStateValue(states.unit.id_type, type);
            img = name ? getImageSource()[name + '.png'] || null : null;
            unitImages.set(type, img);
            return img;
        }

        function getBuildImage(type, level) {
            if (type == null || !states.build?.id_type) return null;
            const lvl = level || 1;
            const key = type * 100 + lvl;
            let img = buildImages.get(key);
            if (img !== undefined) return img;
            const name = getStateValue(states.build.id_type, type);
            img = name ? getImageSource()[name + lvl] || null : null;
            buildImages.set(key, img);
            return img;
        }

        function getBuildDefense(type, level) {
            if (type == null) return 0;
            const levels = getStateValue(states.build?.defend, type);
            return getStateValue(levels, (level || 1) - 1) || 0;
        }

        function getOutlinedUnit(image, color) {
            let byColor = outlineCache.get(image);
            if (!byColor) {
                byColor = new Map();
                outlineCache.set(image, byColor);
            }
            let out = byColor.get(color);
            if (out) return out;

            const pad = CFG.OUTLINE_PAD;
            const w = image.naturalWidth || image.width;
            const h = image.naturalHeight || image.height;

            out = document.createElement('canvas');
            out.width = w + pad * 2;
            out.height = h + pad * 2;
            const c = out.getContext('2d');
            c.imageSmoothingEnabled = false;

            for (let dy = -pad; dy <= pad; dy++) {
                for (let dx = -pad; dx <= pad; dx++) {
                    if (dx || dy) c.drawImage(image, dx + pad, dy + pad);
                }
            }
            c.globalCompositeOperation = 'source-in';
            c.fillStyle = color;
            c.fillRect(0, 0, out.width, out.height);
            c.globalCompositeOperation = 'source-over';
            c.drawImage(image, pad, pad);

            byColor.set(color, out);
            return out;
        }

        function createRectBatch() {
            return { map: new Map(), active: [] };
        }

        function pushRect(batch, color, x, y, w, h) {
            let arr = batch.map.get(color);
            if (!arr) {
                arr = [];
                batch.map.set(color, arr);
            }
            if (arr.length === 0) batch.active.push(color);
            arr.push(x, y, w, h);
        }

        function flushRects(batch) {
            const { map, active } = batch;
            for (let i = 0; i < active.length; i++) {
                const color = active[i];
                const arr = map.get(color);
                ctx.fillStyle = color;
                for (let j = 0; j < arr.length; j += 4) {
                    ctx.fillRect(arr[j], arr[j + 1], arr[j + 2], arr[j + 3]);
                }
            }
        }

        function clearRects(batch) {
            const { map, active } = batch;
            for (let i = 0; i < active.length; i++) map.get(active[i]).length = 0;
            active.length = 0;
        }

        const bgBatch = createRectBatch();
        const borderBatch = createRectBatch();
        const selBatch = createRectBatch();
        const images_ = [];
        const unitImgs = [];
        const iconImgs = [];
        const buildLocks = [];
        const unitLocks = [];
        const bars = [];

        const TEXT_NAMES = ['defense', 'unit', 'warning', 'timerBuild', 'timerUnit', 'city'];
        const texts = { city: [], defense: [], unit: [], warning: [], timerBuild: [], timerUnit: [] };

        function clearBatches() {
            clearRects(bgBatch);
            clearRects(borderBatch);
            clearRects(selBatch);
            images_.length = 0;
            unitImgs.length = 0;
            iconImgs.length = 0;
            buildLocks.length = 0;
            unitLocks.length = 0;
            bars.length = 0;
            for (let i = 0; i < TEXT_NAMES.length; i++) texts[TEXT_NAMES[i]].length = 0;
        }

        let textStyles = null;
        let stylesPixelSize = -1;

        function buildTextStyles(P) {
            stylesPixelSize = P;
            textStyles = {
                city: { font: `${P / 3}px "JetBrains Mono", monospace`, align: 'center', base: 'alphabetic', fill: '#fff' },
                defense: { font: `${P / 3}px Arial`, align: 'right', base: 'top', fill: '#fff', stroke: 'rgba(0,0,0,.8)', width: 2 },
                unit: { font: `bold ${P / 3}px Arial`, align: 'center', base: 'middle', fill: '#fff', stroke: '#000', width: 2 },
                warning: { font: `bold ${P / 2}px Arial`, align: 'center', base: 'middle', fill: '#f44' },
                timerBuild: { font: `bold ${P / 4.5}px "JetBrains Mono", monospace`, align: 'center', base: 'middle', fill: '#ffffff', stroke: '#000', width: 1.5 },
                timerUnit: { font: `bold ${P / 4.5}px "JetBrains Mono", monospace`, align: 'center', base: 'middle', fill: '#4fc3f7', stroke: '#000', width: 1.5 }
            };
        }

        let P = 0;
        let frameTime = 0;
        let borderWidth = 1;
        let nextTimerUpdate = Infinity;
        let myId = null;
        let selection = null;
        let isPixel = false;
        const depleteIds = { logger: -1, quarry: -1, metallurgical: -1, gold: -1 };

        function addBorder(batch, color, px, py, w) {
            pushRect(batch, color, px, py, P, w);
            pushRect(batch, color, px, py + P - w, P, w);
            pushRect(batch, color, px, py + w, w, P - w * 2);
            pushRect(batch, color, px + P - w, py + w, w, P - w * 2);
        }

        function addImage(arr, img, x, y, w, h) {
            arr.push(img, x, y, w, h);
        }

        function drawImages(arr) {
            for (let i = 0; i < arr.length; i += 5) {
                ctx.drawImage(arr[i], arr[i + 1], arr[i + 2], arr[i + 3], arr[i + 4]);
            }
        }

        function lockLabel(timer) {
            const remaining = timer * 1000 - frameTime;
            if (remaining <= 0) return '';
            const minutes = Math.ceil(remaining / 60000);
            const next = frameTime + remaining - (minutes - 1) * 60000;
            if (next < nextTimerUpdate) nextTimerUpdate = next;
            return minutesStr(minutes);
        }

        function collectCell(cell, x, y, detailed) {
            const px = x * P;
            const py = y * P;
            const userColor = cell.user_color;

            pushRect(bgBatch, userColor || CFG.NEUTRAL_COLOR, px, py, P, P);

            if (detailed) {
                const inv = cell.invader_color;
                if (inv && inv !== userColor) addBorder(borderBatch, inv, px, py, borderWidth);
            }

            const buildType = cell.build_type;
            if (buildType != null) {
                const img = getBuildImage(buildType, cell.build_level);
                if (img) addImage(images_, img, px, py, P, P);
                if (cell.city_name) texts.city.push(cityName(cell.city_name), px + P / 2, py - P / 4);
            }

            const armyType = cell.army_type;
            const armyCount = cell.army_count;
            const hasArmy = armyType != null && armyCount > 0;
            if (hasArmy) {
                const unitImg = getUnitImage(armyType);
                if (unitImg) {
                    const armyColor = cell.army_color;
                    if (detailed && armyColor) {
                        const out = getOutlinedUnit(unitImg, armyColor);
                        const w = unitImg.naturalWidth || unitImg.width;
                        const h = unitImg.naturalHeight || unitImg.height;
                        const padX = CFG.OUTLINE_PAD * P / w;
                        const padY = CFG.OUTLINE_PAD * P / h;
                        addImage(unitImgs, out, px - padX, py - padY, P + padX * 2, P + padY * 2);
                    } else {
                        addImage(unitImgs, unitImg, px, py, P, P);
                    }
                }
                if (detailed) texts.unit.push(numStr(armyCount), px + P / 2, py + P * 0.78);
            }

            if (!detailed) return;

            if (hasArmy && cell.unit_sleep > 0) {
                const maxDelay = getStateValue(states.unit?.stat, armyType)?.delay || 1;
                const barW = P * 0.8;
                const fillW = barW * (1 - cell.unit_sleep / maxDelay);
                bars.push(px + (P - barW) / 2, py + P * 0.9, barW, P * 0.1, fillW > 0 ? fillW : 0);
            }

            if (buildType != null) {
                let depleted = false;
                if (buildType === depleteIds.logger) depleted = cell.wood <= 0;
                else if (buildType === depleteIds.quarry) depleted = cell.stone <= 0;
                else if (buildType === depleteIds.metallurgical) depleted = cell.iron <= 0;
                else if (buildType === depleteIds.gold) depleted = cell.gold <= 0;

                if (depleted) {
                    if (emojiSprites.error) {
                        const s = P * 0.6;
                        addImage(iconImgs, emojiSprites.error, px + (P - s) / 2, py + (P - s) / 2, s, s);
                    } else {
                        texts.warning.push('❗', px + P / 2, py + P / 2);
                    }
                }
            }

            if (cell.user_id !== myId && cell.invader_id !== myId) {
                const defense = 1 + getBuildDefense(buildType, cell.build_level);
                if (defense > 1 || !CFG.HIDE_DEFAULT_DEFENSE) {
                    if (emojiSprites.shield) {
                        const s = P * 0.5;
                        addImage(iconImgs, emojiSprites.shield, px + P - s, py, s, s);
                        texts.defense.push(numStr(defense), px + P - 2, py + 2);
                    } else {
                        texts.defense.push('🛡️' + defense, px + P - 2, py + 2);
                    }
                }
            } else if (selection) {
                addBorder(selBatch, SEL_COLORS.own, px, py, Math.max(1, 2 / camera.scale));
            }

            const buildTime = buildType != null && typeof cell.build_timer === 'number' ? lockLabel(cell.build_timer) : '';
            const unitTime = hasArmy && typeof cell.unit_timer === 'number' ? lockLabel(cell.unit_timer) : '';
            if (buildTime) {
                buildLocks.push(px, py);
                if (!hasArmy) texts.timerBuild.push(buildTime, px + P / 2, py + P / 2);
            }
            if (unitTime) {
                unitLocks.push(px, py);
                texts.timerUnit.push(unitTime, px + P / 2, py + P / 2);
            }
        }

        function collectSelectionList(list, color, width, minX, minY, maxX, maxY) {
            if (!list || list.length === 0) return;
            for (let i = 0, len = list.length; i < len; i += 2) {
                const x = list[i];
                const y = list[i + 1];
                if (x < minX || x > maxX || y < minY || y > maxY) continue;
                addBorder(selBatch, color, x * P, y * P, width);
            }
        }

        function collectSelection(minX, minY, maxX, maxY) {
            if (!selection) return;
            const s = camera.scale;
            collectSelectionList(selection.moves, SEL_COLORS.move, Math.max(1, 2 / s), minX, minY, maxX, maxY);
            collectSelectionList(selection.attacks, SEL_COLORS.attack, Math.max(1, 3 / s), minX, minY, maxX, maxY);
            if (selection.x >= minX && selection.x <= maxX && selection.y >= minY && selection.y <= maxY) {
                addBorder(selBatch, SEL_COLORS.selected, selection.x * P, selection.y * P, Math.max(2, 4 / s));
            }
        }

        function flushTexts() {
            for (let n = 0; n < TEXT_NAMES.length; n++) {
                const name = TEXT_NAMES[n];
                const arr = texts[name];
                if (arr.length === 0) continue;
                const st = textStyles[name];

                ctx.font = st.font;
                ctx.textAlign = st.align;
                ctx.textBaseline = st.base;

                if (st.stroke) {
                    ctx.strokeStyle = st.stroke;
                    ctx.lineWidth = st.width;
                    ctx.lineJoin = 'round';
                    for (let i = 0; i < arr.length; i += 3) ctx.strokeText(arr[i], arr[i + 1], arr[i + 2]);
                }
                ctx.fillStyle = st.fill;
                for (let i = 0; i < arr.length; i += 3) ctx.fillText(arr[i], arr[i + 1], arr[i + 2]);
            }
        }

        function flushBatches() {
            flushRects(bgBatch);
            flushRects(borderBatch);

            drawImages(images_);

            if (buildLocks.length) {
                ctx.fillStyle = 'rgba(3, 2, 0, 0.6)';
                for (let i = 0; i < buildLocks.length; i += 2) ctx.fillRect(buildLocks[i], buildLocks[i + 1], P, P);
            }

            drawImages(unitImgs);

            if (unitLocks.length) {
                ctx.fillStyle = 'rgba(0,30,110,.5)';
                for (let i = 0; i < unitLocks.length; i += 2) ctx.fillRect(unitLocks[i], unitLocks[i + 1], P, P);
            }

            drawImages(iconImgs);

            if (bars.length) {
                ctx.fillStyle = 'rgba(0,0,0,.7)';
                for (let i = 0; i < bars.length; i += 5) ctx.fillRect(bars[i], bars[i + 1], bars[i + 2], bars[i + 3]);
                ctx.fillStyle = '#FFD700';
                for (let i = 0; i < bars.length; i += 5) {
                    if (bars[i + 4] > 0) ctx.fillRect(bars[i], bars[i + 1], bars[i + 4], bars[i + 3]);
                }
                ctx.strokeStyle = 'rgba(255,255,255,.5)';
                ctx.lineWidth = 1;
                for (let i = 0; i < bars.length; i += 5) ctx.strokeRect(bars[i], bars[i + 1], bars[i + 2], bars[i + 3]);
            }

            flushRects(selBatch);
            flushTexts();
        }

        function prepareFrame(wallTime) {
            P = PIXEL_SIZE;
            frameTime = wallTime;
            myId = userData.id;
            selection = typeof selectUnit !== 'undefined' && selectUnit ? selectUnit : null;
            borderWidth = Math.max(0.35, 1.5 / camera.scale);
            if (stylesPixelSize !== P) buildTextStyles(P);

            const typeIds = states.build?.type_id;
            if (typeIds) {
                depleteIds.logger = getStateValue(typeIds, 'logger');
                depleteIds.quarry = getStateValue(typeIds, 'quarry');
                depleteIds.metallurgical = getStateValue(typeIds, 'metallurgical');
                depleteIds.gold = getStateValue(typeIds, 'gold');
            }
        }

        function buildScene() {
            const scale = camera.scale;
            const cellsPerPixel = 1 / scale;

            const minX = Math.floor(-camera.x / scale / P);
            const minY = Math.floor(-camera.y / scale / P);
            const maxX = Math.ceil((canvas.width - camera.x) / scale / P);
            const maxY = Math.ceil((canvas.height - camera.y) / scale / P);

            if (cellsPerPixel > CFG.COARSE_THRESHOLD) {
                const step = Math.max(1, Math.floor(cellsPerPixel * CFG.COARSE_STEP_FACTOR));
                const size = P * step;
                const startX = Math.floor(minX / step) * step;
                const startY = Math.floor(minY / step) * step;
                for (let y = startY; y <= maxY; y += step) {
                    const row = grid[y];
                    if (!row) continue;
                    for (let x = startX; x <= maxX; x += step) {
                        const cell = row[x];
                        if (cell) pushRect(bgBatch, cell.invader_color || cell.user_color || CFG.NEUTRAL_COLOR, x * P, y * P, size, size);
                    }
                }
                return;
            }

            const detailed = cellsPerPixel <= CFG.DETAIL_THRESHOLD;
            for (let y = minY; y <= maxY; y++) {
                const row = grid[y];
                if (!row) continue;
                for (let x = minX; x <= maxX; x++) {
                    const cell = row[x];
                    if (cell) collectCell(cell, x, y, detailed);
                }
            }
            if (detailed && selection) collectSelection(minX, minY, maxX, maxY);
        }

        function render(wallTime) {
            lastRenderAt = wallTime;
            renderCache.cameraX = camera.x;
            renderCache.cameraY = camera.y;
            renderCache.cameraScale = camera.scale;
            renderCache.needsRedraw = false;
            nextTimerUpdate = Infinity;

            prepareFrame(wallTime);
            clearBatches();
            buildScene();

            ctx.clearRect(0, 0, canvas.width, canvas.height);
            ctx.save();
            ctx.translate(camera.x, camera.y);
            ctx.scale(camera.scale, camera.scale);
            ctx.imageSmoothingEnabled = !isPixel;
            flushBatches();
            Particles.updateAndDrawAll(ctx);
            ctx.restore();
        }

        const fpsCounter = document.getElementById('fps-counter');
        let then = performance.now();
        const FORCE_REDRAW_INTERVAL = 10000;
        let lastRenderAt = 0;
        let fpsTime = then;
        let frames = 0;
        let lastGraphics = null;
        let lastPixelSize = -1;

        function updateFps(now) {
            frames++;
            if (now - fpsTime < 1000) return;
            const fps = Math.round(frames * 1000 / (now - fpsTime));
            if (fpsCounter) {
                fpsCounter.textContent = fps;
                fpsCounter.style.color = fps >= 55 ? '#4CAF50' : fps >= 30 ? '#FFC107' : '#F44336';
            }
            fpsTime = now;
            frames = 0;
        }

        function moveCamera() {
            const left = keys.ArrowLeft || keys.KeyA;
            const right = keys.ArrowRight || keys.KeyD;
            const up = keys.ArrowUp || keys.KeyW;
            const down = keys.ArrowDown || keys.KeyS;
            if (!(left || right || up || down)) return;

            if (left) camera.x += CAMERA_SPEED;
            if (right) camera.x -= CAMERA_SPEED;
            if (up) camera.y += CAMERA_SPEED;
            if (down) camera.y -= CAMERA_SPEED;
            sendCameraUpdate();
        }

        function frame() {
            requestAnimationFrame(frame);

            const now = performance.now();
            updateFps(now);

            const interval = gameSettings.fpsInterval || 1000 / 60;
            const elapsed = now - then;
            if (elapsed < interval - 1) return;
            then = now - (elapsed % interval);

            moveCamera();

            isPixel = gameSettings.graphics === 'pixel';
            if (lastGraphics !== gameSettings.graphics || lastPixelSize !== PIXEL_SIZE) {
                if (lastGraphics !== null) {
                    unitImages.clear();
                    buildImages.clear();
                }
                lastGraphics = gameSettings.graphics;
                lastPixelSize = PIXEL_SIZE;
                renderCache.needsRedraw = true;
            }

            const wallTime = Date.now();
            const changed = camera.x !== renderCache.cameraX || camera.y !== renderCache.cameraY || camera.scale !== renderCache.cameraScale;
            const forceRedraw = wallTime - lastRenderAt >= FORCE_REDRAW_INTERVAL;

            if (changed || renderCache.needsRedraw || wallTime >= nextTimerUpdate || forceRedraw) {
                render(wallTime);
            }

            if (Particles.explosions.length > 0) renderCache.needsRedraw = true;
        }

        requestAnimationFrame(frame);

        return {
            clearCaches,
            requestRedraw() {
                renderCache.needsRedraw = true;
            }
        };
    })();
}));