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
    CELL_ENERGY_COST,
    CELL_REMOVE_COOLDOWN
} from '/js/game/config.js';
import { images, low32images, loadAllImages, buildingMaxLevels } from '/js/game/images.js';
import { createEmojiSprites } from '/js/game/emojiSprites.js';
import { showNotification } from '/js/game/notifications.js';
import { dialogs, replaceNativeDialogs } from '/js/game/dialogs.js';
import { gameSettings, openSettings } from '/js/game/settings.js';
import { exitGame } from '/js/game/exit.js';
import { cellInfo } from '/js/game/cell_info.js';
import { updateStats, setMoveTimer } from '/js/game/update_stats.js';
import { getPrice } from '/js/game/prices.js';
import { openMail, onMailNew, refreshBadge } from '/js/game/mail.js';
import { openLeaders, setLeadersServerId } from '/js/game/liders.js';
import { openVassals } from '/js/game/vassals.js';
import { openMarket } from '/js/game/market.js';
import { openPacts } from '/js/game/pacts.js';
import { openClans } from '/js/game/clans.js';
import { openQuests, onQuestPush } from '/js/game/quests.js';
import { initChat, onChatPush } from '/js/game/chat.js';

replaceNativeDialogs();

document.addEventListener('DOMContentLoaded', async function () {
    const audioCache = new Map();
    const cellImageSource = () => gameSettings.graphics === 'pixel' ? low32images : images;

    const canvas = document.getElementById('game');
    const ctx = canvas.getContext('2d');
    ctx.imageSmoothingEnabled = false;
    ctx.mozImageSmoothingEnabled = false;
    ctx.webkitImageSmoothingEnabled = false;
    ctx.msImageSmoothingEnabled = false;

    const grid = { _rowCounts: {} };
    const renderCache = { cameraX: null, cameraY: null, cameraScale: null, needsRedraw: true };
    const camera = { x: 0, y: 0, scale: 3 };
    const keys = { ArrowLeft: false, ArrowRight: false, ArrowUp: false, ArrowDown: false };

    let userData = {};
    let states = {};
    let selectUnit = null;
    let emojiSprites = { high: {}, low: {} };
    let lastCameraUpdate = 0;
    let longPressTimeout = null;
    let isDragging = false;
    let isPinching = false;
    let dragStartX = 0;
    let dragStartY = 0;
    let dragCameraX = 0;
    let dragCameraY = 0;
    let tapStartX = 0;
    let tapStartY = 0;
    let initialPinchDistance = 0;
    let initialScale = 1;
    let initialChunksResolve = null;

    function sanitizeAndDisplay(text) {
        return text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
    }

    function getStateValue(collection, key) {
        return collection instanceof Map ? collection.get(key) : collection?.[key];
    }

    function getChunkBounds(chunkKey) {
        const [chunkX, chunkY] = chunkKey.split(',').map(Number);
        return {
            xMin: chunkX * CHUNK_SIZE, xMax: (chunkX + 1) * CHUNK_SIZE - 1,
            yMin: chunkY * CHUNK_SIZE, yMax: (chunkY + 1) * CHUNK_SIZE - 1
        };
    }

    function addCell(x, y, cellData) {
        if (!grid[y]) {
            grid[y] = {};
            grid._rowCounts[y] = 0;
        }
        if (!grid[y][x]) grid._rowCounts[y]++;
        grid[y][x] = cellData;
    }

    function deleteCell(x, y) {
        if (!grid[y] || !grid[y][x]) return;
        delete grid[y][x];
        grid._rowCounts[y]--;
        if (grid._rowCounts[y] === 0) {
            delete grid[y];
            delete grid._rowCounts[y];
        }
    }

    function requestUserData() {
        sendCallbackMessage("user_get_data", function (err, response) {
            if (err) {
                showNotification(String(err?.message || i18n.t('game.unknown_error')), "error");
                return;
            }
            if (response.data) {
                userData = response.data;
                updateStats(userData, states);
            }
        });
    }

    async function refreshUserData() {
        const response = await sendAsyncMessage("user_get_data");
        userData = response.data;
        updateStats(userData, states);
        return userData;
    }

    function requestBuildUpgradeAll(item) {
        const buildTypeId = getStateValue(states.build?.type_id, item.dataset.factoryKey);
        if (typeof buildTypeId !== 'number') {
            showNotification(i18n.t('game.upgrade_type_missing'), 'error');
            return;
        }
        item.disabled = true;
        sendCallbackMessage("grid_build_upgrade_all", function (err, response) {
            item.disabled = false;
            if (err) {
                showNotification(String(err.message || i18n.t('game.upgrade_failed')), "error");
                return;
            }
            const upgraded = response.data?.upgraded || 0;
            const reason = response.data?.reason;
            if (upgraded > 0) {
                showNotification(i18n.t('game.upgrade_done', { count: upgraded }), 'success');
                sendMessage("user_get_data");
            } else {
                showNotification(i18n.t(reason || 'game.upgrade_none'), 'info');
            }
        }, { build_type: buildTypeId });
    }

    function updateHudCoords() {
        const hudCoords = document.getElementById('hud-coords');
        if (!hudCoords) return;
        const worldX = Math.floor((canvas.width / 2 - camera.x) / camera.scale / PIXEL_SIZE);
        const worldY = Math.floor((canvas.height / 2 - camera.y) / camera.scale / PIXEL_SIZE);
        hudCoords.textContent = `${worldX}, ${worldY}  |  ${Math.round(camera.scale * 100)}%`;
    }

    function sendCameraUpdate(skip_delay) {
        const now = Date.now();
        if (!skip_delay && now - lastCameraUpdate < 300) return;
        lastCameraUpdate = now;
        sendMessage("user_camera", {
            width: canvas.width,
            height: canvas.height,
            scale: camera.scale,
            x: Math.ceil(camera.x),
            y: Math.ceil(camera.y)
        });
        updateHudCoords();
    }

    function resizeCanvas() {
        const wrapper = canvas.parentElement;
        const displayWidth = Math.floor(wrapper.clientWidth);
        const displayHeight = Math.floor(wrapper.clientHeight);
        if (canvas.width === displayWidth && canvas.height === displayHeight) return;
        canvas.width = displayWidth;
        canvas.height = displayHeight;
        ctx.imageSmoothingEnabled = false;
        ctx.mozImageSmoothingEnabled = false;
        ctx.webkitImageSmoothingEnabled = false;
        renderCache.needsRedraw = true;
    }

    function onWindowResize() {
        resizeCanvas();
        sendCameraUpdate();
    }

    function playSound(soundFile, volume = 0.6) {
        if (!gameSettings.sound) return;
        let audio = audioCache.get(soundFile);
        if (!audio) {
            audio = new Audio();
            audio.preload = 'auto';
            audio.src = soundFile;
            audioCache.set(soundFile, audio);
        }
        audio.volume = Math.max(0, Math.min(volume, 1));
        audio.currentTime = 0;
        audio.play().catch(error => console.error('Playback error:', error));
    }

    function getVolumeByDistance(attackX, attackY) {
        const distance = Math.max(1, Math.hypot(
            attackX * PIXEL_SIZE - camera.x,
            attackY * PIXEL_SIZE - camera.y
        ));
        const normalizedDistance = Math.min(1, 1000 / distance);
        return Math.max(0.1, 1 - normalizedDistance * normalizedDistance);
    }

    function spawnAttackEffect(x, y, tx, ty, unitName, volume) {
        if (unitName && hasUnitAbility(getStateValue(states.unit?.type_id, unitName), 'nuclear')) {
            Particles.createParticles(x, y, 15, 'red', 1, 'bullet', tx, ty);
            Particles.createParticles(tx, ty, undefined, 'red', 30);
            playSound('res/sounds/nuclear.mp3', volume);
            return;
        }
        switch (unitName) {
            case 'unit':
                Particles.createParticles(x, y, undefined, 'yellow', 1, 'bullet', tx, ty);
                Particles.createParticles(tx, ty, undefined, 'orange', 8);
                playSound('res/sounds/unit.mp3', volume);
                break;
            case 'tank':
                Particles.createParticles(x, y, 10, 'green', 1, 'bullet', tx, ty);
                Particles.createParticles(tx, ty, undefined, 'orange', 10);
                playSound('res/sounds/tank.mp3', volume);
                break;
            case 'artillery':
                Particles.createParticles(x, y, 10, 'green', 1, 'bullet', tx, ty);
                Particles.createParticles(tx, ty, undefined, 'red', 20);
                playSound('res/sounds/artillery.mp3', volume);
                break;
            default:
                Particles.createParticles(x, y, undefined, 'yellow', 1, 'bullet', tx, ty);
                Particles.createParticles(tx, ty, undefined, 'orange', 8);
                playSound('res/sounds/unit.mp3', volume);
                break;
        }
    }

    function getPixelCoords(clientX, clientY) {
        const rect = canvas.getBoundingClientRect();
        if (!rect) return { pixelX: NaN, pixelY: NaN };
        return {
            pixelX: Math.floor((clientX - rect.left - camera.x) / camera.scale / PIXEL_SIZE),
            pixelY: Math.floor((clientY - rect.top - camera.y) / camera.scale / PIXEL_SIZE)
        };
    }

    function getCellRemoveRemaining() {
        const last = userData?.cell_remove_at;
        if (typeof last !== 'number' || last <= 0) return 0;
        const remaining = CELL_REMOVE_COOLDOWN - Math.floor(Date.now() / 1000 - last);
        return remaining > 0 ? remaining : 0;
    }

    function getCellUnitTimerRemaining(cell) {
        if (typeof cell?.unit_timer !== 'number' || cell.unit_timer <= 0) return 0;
        const remaining = cell.unit_timer - Math.floor(Date.now() / 1000);
        return remaining > 0 ? remaining : 0;
    }

    function getCellBuildTimerRemaining(cell) {
        if (typeof cell?.build_timer !== 'number' || cell.build_timer <= 0) return 0;
        const remaining = cell.build_timer - Math.floor(Date.now() / 1000);
        return remaining > 0 ? remaining : 0;
    }

    function splitClanOk(cell) {
        const myClanIds = Array.isArray(userData.clan_members) ? userData.clan_members : null;
        if (!myClanIds || myClanIds.length === 0) return false;
        const sourceFlag = typeof cell?.invader_id === 'number' ? cell.invader_id : null;
        if (sourceFlag === null || sourceFlag === userData.id) return true;
        return myClanIds.indexOf(sourceFlag) !== -1;
    }

    function getSplitNeighborState(n, ownerId, clanOk) {
        if (!n) return { status: 'none', color: null };
        const hasArmy = typeof n.army_type === 'number' && typeof n.army_count === 'number' && n.army_count > 0;
        const myClanIds = Array.isArray(userData.clan_members) ? userData.clan_members : null;
        const mine = n.user_id === ownerId || n.invader_id === ownerId
            || (!!clanOk && !!myClanIds
                && ((typeof n.user_id === 'number' && myClanIds.indexOf(n.user_id) !== -1)
                    || (typeof n.invader_id === 'number' && myClanIds.indexOf(n.invader_id) !== -1)));
        const color = n.user_color || n.invader_color || null;
        if (mine && !hasArmy) return { status: 'free', color: color };
        if (mine) return { status: 'busy', color: color };
        return { status: 'foreign', color: color };
    }

    function getSplitTarget(cell) {
        const ownerId = userData.id;
        const clanOk = splitClanOk(cell);
        const directions = [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [-1, -1], [1, -1], [-1, 1]];
        for (let i = 0; i < directions.length; i++) {
            const dx = directions[i][0];
            const dy = directions[i][1];
            const state = getSplitNeighborState(grid[cell.y + dy]?.[cell.x + dx], ownerId, clanOk);
            if (state.status === 'free') return { dx: dx, dy: dy };
        }
        return null;
    }

    function getSplitNeighbors(cell) {
        const ownerId = userData.id;
        const clanOk = splitClanOk(cell);
        return {
            right: getSplitNeighborState(grid[cell.y]?.[cell.x + 1], ownerId, clanOk),
            left: getSplitNeighborState(grid[cell.y]?.[cell.x - 1], ownerId, clanOk),
            down: getSplitNeighborState(grid[cell.y + 1]?.[cell.x], ownerId, clanOk),
            up: getSplitNeighborState(grid[cell.y - 1]?.[cell.x], ownerId, clanOk)
        };
    }

    function hasUnitAbility(armyType, ability) {
        const col = states.unit?.ability;
        if (!col) return false;
        const list = col instanceof Map ? col.get(armyType)
            : Array.isArray(col) ? col[armyType - 1]
            : col[armyType];
        if (!list) return false;
        for (let i = 0; i < list.length; i++) {
            if (list[i] === ability) return true;
        }
        return false;
    }

    function getCellMenuData(cell) {
        const own = !!cell && cell.user_id === userData.id;
        const data = {
            color: cell?.user_color,
            invader_color: cell?.invader_color || null,
            invader_id: typeof cell?.invader_id === 'number' ? cell.invader_id : null,
            own: own,
            can_build: own && cell.build_type == null,
            states: states,
            user: userData,
            images: cellImageSource(),
            destroy_timer: getCellRemoveRemaining(),
            unit_timer: getCellUnitTimerRemaining(cell),
            build_timer: getCellBuildTimerRemaining(cell)
        };
        if (!cell) return data;
        data.wood = cell.wood ?? 0;
        data.stone = cell.stone ?? 0;
        data.iron = cell.iron ?? 0;
        data.gold = cell.gold ?? 0;
        data.can_split = cell.army_type != null && cell.army_count > 0;
        if (data.can_split) {
            const unitName = states.unit?.id_type ? getStateValue(states.unit.id_type, cell.army_type) : null;
            data.unit_name = unitName || null;
            data.unit_image = unitName ? cellImageSource()[unitName + '.png'] || null : null;
            data.army_count = cell.army_count;
            data.split_target = getSplitTarget(cell);
            data.split_neighbors = getSplitNeighbors(cell);
        }
        if (cell.build_type == null) return data;
        const level = cell.build_level || 1;
        const name = states.build?.id_type ? getStateValue(states.build.id_type, cell.build_type) : null;
        data.build_name = name || null;
        data.build_type = cell.build_type;
        data.build_level = level;
        data.build_level_max = name ? buildingMaxLevels[name] || null : null;
        data.build_image = name ? cellImageSource()[name + level] || null : null;
        data.build_next_image = name ? cellImageSource()[name + (level + 1)] || null : null;
        const unitTypes = states.build?.unit ? getStateValue(states.build.unit, cell.build_type) : null;
        data.can_recruit = !!unitTypes && (unitTypes instanceof Map ? unitTypes.size > 0 : Object.keys(unitTypes).length > 0);
        return data;
    }

    async function confirmCellBuy(x, y, cellPrice) {
        const rows = [
            {
                label: i18n.t('grid.buy_price'),
                value: i18n.t('grid.buy_price_value', {
                    coins: cellPrice.current.toFixed(2)
                }),
                accent: true
            },
            { label: i18n.t('grid.buy_next_price'), value: cellPrice.next.toFixed(2) },
        ];

        const confirmed = await dialogs.confirm({
            title: i18n.t('grid.buy_title'),
            message: i18n.t('grid.buy_message', { x: x, y: y }),
            rows,
            tone: 'info',
            confirmText: i18n.t('grid.buy_action'),
            cost: CELL_ENERGY_COST,
        });
        if (!confirmed) return;

        sendCallbackMessage("grid_cell_buy", function (buyErr) {
            if (buyErr) {
                showNotification(buyErr?.message || i18n.t('grid.buy_error'), "error");
                return;
            }
            showNotification(i18n.t('grid.buy_success'), 'success');
            sendMessage("user_get_data");
        }, { x: x, y: y });
    }

    function handleTap(clientX, clientY) {
        const { pixelX, pixelY } = getPixelCoords(clientX, clientY);
        const cell = grid[pixelY]?.[pixelX];

        if (cell) {
            if (selectUnit) {
                const moves = selectUnit.moves;
                const attacks = selectUnit.attacks;
                const sx = selectUnit.x;
                const sy = selectUnit.y;

                for (let i = 0; i < moves.length; i += 2) {
                    if (moves[i] === pixelX && moves[i + 1] === pixelY) {
                        selectUnit = null;
                        renderCache.needsRedraw = true;
                        sendCallbackMessage("grid_unit_move", function (err) {
                            if (err) {
                                showNotification(err?.message || i18n.t('unit.move_failed'), "error");
                                return;
                            }
                            showNotification(i18n.t('unit.move_success'), "success");
                            sendMessage("user_get_data");
                        }, { x: sx, y: sy, tx: pixelX, ty: pixelY });
                        return;
                    }
                }

                if (sx === pixelX && sy === pixelY) {
                    selectUnit = null;
                    renderCache.needsRedraw = true;
                    cellInfo.open(sx, sy, getCellMenuData(grid[sy]?.[sx]));
                    return;
                }

                for (let i = 0; i < attacks.length; i += 2) {
                    if (attacks[i] === pixelX && attacks[i + 1] === pixelY) {
                        selectUnit = null;
                        renderCache.needsRedraw = true;
                        sendCallbackMessage("grid_unit_attack", function (err, response) {
                            if (err) {
                                showNotification(err?.message || i18n.t('unit.attack_failed'), "error");
                                return;
                            }
                            const outcome = response?.data;
                            if (outcome?.cell_removed) {
                                showNotification(i18n.t('unit.attack_destroyed'), "success");
                            } else if (outcome?.captured) {
                                showNotification(i18n.t('unit.attack_captured'), "success");
                            } else {
                                showNotification(i18n.t('unit.attack_success'), "success");
                            }
                            sendMessage("user_get_data");
                        }, { x: sx, y: sy, tx: pixelX, ty: pixelY });
                        return;
                    }
                }
            }

            if (cell.army_id === userData.id && cell.army_count > 0) {
                const nowSec = Date.now() / 1000;
                const armyType = cell.army_type;
                if (
                    (typeof cell.unit_timer === 'number' && cell.unit_timer > nowSec) ||
                    typeof armyType !== 'number'
                ) {
                    selectUnit = null;
                    renderCache.needsRedraw = true;
                    cellInfo.open(pixelX, pixelY, getCellMenuData(cell));
                    return;
                }

                const collection = states.unit?.stat;
                const unitStat = collection
                    ? (collection instanceof Map ? collection.get(armyType) : collection[armyType])
                    : null;
                const moveRange = unitStat && Number(unitStat.move) ? Number(unitStat.move) : 0;
                const attackRange = unitStat && Number(unitStat.distance) ? Number(unitStat.distance) : 0;
                const isNuclear = hasUnitAbility(armyType, 'nuclear');
                const canOccupy = !hasUnitAbility(armyType, 'no_occupation');
                const canDamageBuildings = Number(unitStat?.build_damage) > 0;
                const capitalTypeId = getStateValue(states.build?.type_id, 'capital');
                const moves = [];
                const attacks = [];
                const myId = userData.id;
                const sourceFlag = typeof cell.invader_id === 'number' ? cell.invader_id : null;
                const myClanIds = Array.isArray(userData.clan_members) ? userData.clan_members : null;
                const hasClan = !!myClanIds && myClanIds.length > 0;
                const isOwnClanSide = function (id) {
                    if (id === myId) return true;
                    return hasClan && typeof id === 'number' && myClanIds.indexOf(id) !== -1;
                };
                const isClanmate = function (id) {
                    return hasClan && typeof id === 'number' && id !== myId && myClanIds.indexOf(id) !== -1;
                };
                const foreignFlag = sourceFlag !== null && !isOwnClanSide(sourceFlag);

                for (let dy = -moveRange; dy <= moveRange; dy++) {
                    for (let dx = -moveRange; dx <= moveRange; dx++) {
                        if (dx === 0 && dy === 0) continue;
                        if (dx * dx + dy * dy > moveRange * moveRange) continue;
                        const tx = pixelX + dx;
                        const ty = pixelY + dy;
                        const target = grid[ty]?.[tx];
                        if (!target) continue;
                        const moveAllowed = (target.user_id === myId && !target.invader_id)
                            || (sourceFlag !== null && target.invader_id === sourceFlag)
                            || (sourceFlag === null && target.invader_id === myId)
                            || (hasClan && !foreignFlag
                                && ((target.invader_id == null
                                        && typeof target.user_id === 'number'
                                        && target.user_id !== myId
                                        && isOwnClanSide(target.user_id))
                                    || (typeof target.invader_id === 'number'
                                        && target.invader_id !== sourceFlag
                                        && isOwnClanSide(target.invader_id))));
                        if (!moveAllowed) continue;
                        const hasArmy = typeof target.army_type === 'number'
                            && typeof target.army_count === 'number' && target.army_count > 0;
                        if (hasArmy) {
                            if (target.army_id === myId && target.army_type === armyType) moves.push(tx, ty);
                        } else {
                            moves.push(tx, ty);
                        }
                    }
                }

                const moveSet = new Set();

                for (let i = 0; i < moves.length; i += 2) {
                    moveSet.add(moves[i] + ':' + moves[i + 1]);
                }

                for (let dy = -attackRange; dy <= attackRange; dy++) {
                    for (let dx = -attackRange; dx <= attackRange; dx++) {
                        if (dx === 0 && dy === 0) continue;
                        const distSq = dx * dx + dy * dy;
                        if (distSq > attackRange * attackRange) continue;
                        const target = grid[pixelY + dy]?.[pixelX + dx];
                        if (!target) continue;
                        if (moveSet.has((pixelX + dx) + ':' + (pixelY + dy))) continue;
                        if (hasClan
                            && (isClanmate(target.user_id)
                                || isClanmate(target.invader_id)
                                || isClanmate(target.army_id))) continue;
                        const hasEnemyArmy = typeof target.army_type === 'number'
                            && typeof target.army_count === 'number' && target.army_count > 0;
                        if (isNuclear) {
                            if (typeof target.build_type === 'number' && target.build_type === capitalTypeId) continue;
                            if (target.invader_id === myId && target.army_id !== myId) continue;
                            attacks.push(pixelX + dx, pixelY + dy);
                            continue;
                        }
                        if ((target.user_id === myId && !target.invader_id)
                            || target.army_id === myId
                            || (target.invader_id === myId && hasEnemyArmy)
                            || (sourceFlag !== null
                                && (target.user_id === sourceFlag
                                    || target.invader_id === sourceFlag
                                    || target.army_id === sourceFlag))) continue;
                        const canBattle = hasEnemyArmy;
                        const canCapture = canOccupy && distSq === 1 && !hasEnemyArmy;
                        const canSiege = canDamageBuildings && typeof target.build_type === 'number';
                        const isCapital = typeof target.build_type === 'number'
                            && target.build_type === capitalTypeId;
                        if ((!canBattle && !canCapture && !canSiege)
                            || (isCapital && !canBattle && !canCapture)) continue;
                        attacks.push(pixelX + dx, pixelY + dy);
                    }
                }

                const attackSet = new Set();

                for (let i = 0; i < attacks.length; i += 2) {
                    attackSet.add(attacks[i] + ':' + attacks[i + 1]);
                }

                selectUnit = { x: pixelX, y: pixelY, range: moveRange, moves, attacks, attackSet };
                renderCache.needsRedraw = true;
                return;
            }

            selectUnit = null;
            renderCache.needsRedraw = true;
            cellInfo.open(pixelX, pixelY, getCellMenuData(cell));
            return;
        }

        if (selectUnit) {
            selectUnit = null;
            renderCache.needsRedraw = true;
        }

        const directions = [{ dx: 1, dy: 0 }, { dx: -1, dy: 0 }, { dx: 0, dy: 1 }, { dx: 0, dy: -1 }];
        let isAdjacentToPlayer = false;
        for (const dir of directions) {
            const neighbor = grid[pixelY + dir.dy]?.[pixelX + dir.dx];
            if (neighbor && neighbor.user_id === userData.id) {
                isAdjacentToPlayer = true;
                break;
            }
        }
        if (!isAdjacentToPlayer) return;

        const cellPrice = getPrice(states, userData, grid, { kind: 'cell', x: pixelX, y: pixelY });

        if (!cellPrice) {
            showNotification(i18n.t('grid.price_failed'), "error");
            return;
        }

        confirmCellBuy(pixelX, pixelY, cellPrice);
    }

    canvas.addEventListener('mousedown', (e) => {
        tapStartX = e.clientX;
        tapStartY = e.clientY;
        isDragging = true;
        dragStartX = e.clientX;
        dragStartY = e.clientY;
        dragCameraX = camera.x;
        dragCameraY = camera.y;
    });

    canvas.addEventListener('mousemove', (e) => {
        if (!isDragging) return;
        camera.x = dragCameraX + (e.clientX - dragStartX);
        camera.y = dragCameraY + (e.clientY - dragStartY);
        clearTimeout(longPressTimeout);
        longPressTimeout = null;
        sendCameraUpdate();
    });

    canvas.addEventListener('mouseup', (e) => {
        if (Math.abs(e.clientX - tapStartX) < TAP_THRESHOLD && Math.abs(e.clientY - tapStartY) < TAP_THRESHOLD) {
            handleTap(e.clientX, e.clientY);
        }
        clearTimeout(longPressTimeout);
        longPressTimeout = null;
        isDragging = false;
    });

    canvas.addEventListener('mouseleave', () => {
        clearTimeout(longPressTimeout);
        longPressTimeout = null;
        isDragging = false;
    });

    canvas.addEventListener('touchstart', (e) => {
        e.preventDefault();
        if (e.touches.length === 1) {
            const touch = e.touches[0];
            tapStartX = touch.clientX;
            tapStartY = touch.clientY;
            isDragging = true;
            dragStartX = touch.clientX;
            dragStartY = touch.clientY;
            dragCameraX = camera.x;
            dragCameraY = camera.y;
        } else if (e.touches.length === 2) {
            isDragging = false;
            isPinching = true;
            const touch1 = e.touches[0];
            const touch2 = e.touches[1];
            initialPinchDistance = Math.hypot(touch1.clientX - touch2.clientX, touch1.clientY - touch2.clientY);
            initialScale = camera.scale;
            dragStartX = (touch1.clientX + touch2.clientX) / 2;
            dragStartY = (touch1.clientY + touch2.clientY) / 2;
            dragCameraX = camera.x;
            dragCameraY = camera.y;
        }
    });

    canvas.addEventListener('touchmove', (e) => {
        e.preventDefault();
        if (e.touches.length === 1 && isDragging) {
            const touch = e.touches[0];
            camera.x = dragCameraX + (touch.clientX - dragStartX);
            camera.y = dragCameraY + (touch.clientY - dragStartY);
            sendCameraUpdate();
        } else if (e.touches.length === 2 && isPinching) {
            clearTimeout(longPressTimeout);
            longPressTimeout = null;
            const touch1 = e.touches[0];
            const touch2 = e.touches[1];
            const currentCenterX = (touch1.clientX + touch2.clientX) / 2;
            const currentCenterY = (touch1.clientY + touch2.clientY) / 2;
            camera.x = dragCameraX + (currentCenterX - dragStartX);
            camera.y = dragCameraY + (currentCenterY - dragStartY);

            const currentDistance = Math.hypot(touch1.clientX - touch2.clientX, touch1.clientY - touch2.clientY);
            const newScale = Math.max(0.2, Math.min(initialScale * (currentDistance / initialPinchDistance), 10));
            const rect = canvas.getBoundingClientRect();
            const worldXBefore = (currentCenterX - rect.left - camera.x) / camera.scale;
            const worldYBefore = (currentCenterY - rect.top - camera.y) / camera.scale;
            const worldXAfter = (currentCenterX - rect.left - camera.x) / newScale;
            const worldYAfter = (currentCenterY - rect.top - camera.y) / newScale;
            camera.x += (worldXAfter - worldXBefore) * newScale;
            camera.y += (worldYAfter - worldYBefore) * newScale;
            camera.scale = newScale;

            dragStartX = currentCenterX;
            dragStartY = currentCenterY;
            dragCameraX = camera.x;
            dragCameraY = camera.y;
            initialPinchDistance = currentDistance;
            initialScale = camera.scale;
            sendCameraUpdate();
        }
    });

    canvas.addEventListener('touchend', (e) => {
        e.preventDefault();
        if (e.changedTouches.length === 1 && !isPinching) {
            const touch = e.changedTouches[0];
            if (Math.abs(touch.clientX - tapStartX) < TAP_THRESHOLD && Math.abs(touch.clientY - tapStartY) < TAP_THRESHOLD) {
                handleTap(touch.clientX, touch.clientY);
            }
        }
        clearTimeout(longPressTimeout);
        longPressTimeout = null;
        if (e.touches.length < 2) isPinching = false;
        if (e.touches.length === 0) isDragging = false;
    });

    canvas.addEventListener('touchcancel', () => {
        clearTimeout(longPressTimeout);
        longPressTimeout = null;
        isPinching = false;
        isDragging = false;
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

    canvas.addEventListener('wheel', (e) => {
        if (isDragging) return;
        e.preventDefault();
        const rect = canvas.getBoundingClientRect();
        const mouseX = e.clientX - rect.left;
        const mouseY = e.clientY - rect.top;
        const worldXBefore = (mouseX - camera.x) / camera.scale;
        const worldYBefore = (mouseY - camera.y) / camera.scale;
        const zoomFactor = e.deltaY < 0 ? 1.1 : 0.9;
        const newScale = Math.max(0.2, Math.min(camera.scale * zoomFactor, 10));
        const worldXAfter = (mouseX - camera.x) / newScale;
        const worldYAfter = (mouseY - camera.y) / newScale;
        camera.x += (worldXAfter - worldXBefore) * newScale;
        camera.y += (worldYAfter - worldYBefore) * newScale;
        camera.scale = newScale;
        sendCameraUpdate();
    });

    const settingsBtn = document.getElementById('btn-settings');
    if (settingsBtn) {
        settingsBtn.addEventListener('click', openSettings);
    }

    const questsBtn = document.getElementById('btn-quests');
    if (questsBtn) {
        questsBtn.addEventListener('click', function () {
            openQuests();
            const moreMenu = document.getElementById('dropdown-more');
            if (moreMenu) moreMenu.classList.remove('active');
        });
    }

    const marketBtn = document.getElementById('btn-market');
    if (marketBtn) {
        marketBtn.addEventListener('click', function () {
            openMarket({
                states: states,
                getUser: function () { return userData; },
                refreshUserData: refreshUserData
            });
            const moreMenu = document.getElementById('dropdown-more');
            if (moreMenu) moreMenu.classList.remove('active');
        });
    }

    const exitBtn = document.getElementById('btn-exit');
    if (exitBtn) {
        exitBtn.addEventListener('click', exitGame);
    }

    const mailBtn = document.getElementById('btn-info');
    if (mailBtn) {
        mailBtn.addEventListener('click', openMail);
    }

    const lidersBtn = document.getElementById('btn-liders');
    if (lidersBtn) {
        lidersBtn.addEventListener('click', function () {
            openLeaders();
            const politicsMenu = document.getElementById('dropdown-politics');
            if (politicsMenu) politicsMenu.classList.remove('active');
        });
    }

    const vassalsBtn = document.getElementById('btn-vassals');
    if (vassalsBtn) {
        vassalsBtn.addEventListener('click', function () {
            openVassals();
            const politicsMenu = document.getElementById('dropdown-politics');
            if (politicsMenu) politicsMenu.classList.remove('active');
        });
    }

    const pactsBtn = document.getElementById('btn-pacts');
    if (pactsBtn) {
        pactsBtn.addEventListener('click', function () {
            openPacts();
            const politicsMenu = document.getElementById('dropdown-politics');
            if (politicsMenu) politicsMenu.classList.remove('active');
        });
    }

    const clansBtn = document.getElementById('btn-allians');
    if (clansBtn) {
        clansBtn.addEventListener('click', function () {
            openClans({
                states: states,
                getUser: function () { return userData; },
                refreshUserData: refreshUserData
            });
            const politicsMenu = document.getElementById('dropdown-politics');
            if (politicsMenu) politicsMenu.classList.remove('active');
        });
    }

    const actionsMenu = document.getElementById('dropdown-actions');
    const actionItems = document.querySelectorAll('.upgrade-build-action');
    for (let i = 0; i < actionItems.length; i++) {
        actionItems[i].addEventListener('click', function () {
            requestBuildUpgradeAll(this);
            if (actionsMenu) actionsMenu.classList.remove('active');
        });
    }

    const currentToken = localStorage.getItem('authToken') || sessionStorage.getItem('authToken');
    if (!currentToken) {
        window.location.href = 'index.html';
        return;
    }

    const adminCode = new URLSearchParams(window.location.search).get('admin_code');
    if (adminCode) {
        history.replaceState(null, '', 'game.html');
    }

    try {
        await connectWebSocket(function (data) {
            switch (data.type) {
                case "user_get_data":
                    if (data.data) {
                        userData = data.data;
                        updateStats(userData, states);
                        break;
                    }
                    requestUserData();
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
                    if (initialChunksResolve) initialChunksResolve();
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

                case "cell_remove": {
                    const removed = data.data;
                    deleteCell(removed.x, removed.y);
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
                                if (grid[y][x]) deleteCell(x, y);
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

                case "cell_attack": {
                    const attackData = data.data;
                    const volume = getVolumeByDistance(attackData.tx, attackData.ty);
                    spawnAttackEffect(attackData.x, attackData.y, attackData.tx, attackData.ty, attackData.unit_name, volume);
                    renderCache.needsRedraw = true;
                    break;
                }

                case "tick_info":
                    setMoveTimer(data.last_move, data.move_duration);
                    setLeadersServerId(data.server_id);
                    break;

                case "admin_notify":
                    showNotification(String(data.data?.text || i18n.t('admin.notify_received')), "warning");
                    break;

                case "mail_new":
                    onMailNew(data.data);
                    break;

                case "chat_message":
                    onChatPush(data.data, false);
                    break;

                case "chat_system":
                    onChatPush(data.data, true);
                    break;

                case "quest_completed":
                    onQuestPush();
                    showNotification(i18n.t('quests.completed'), "success");
                    break;

                case "quests_update":
                    onQuestPush();
                    break;

                default:
                    console.error("Unhandled message:", data, "Request ID:", data.request_id || "N/A");
                    break;
            }
        }, currentToken);
    } catch (error) {
        console.error("Failed to connect WebSocket:", error);
    }

    if (adminCode) {
        try {
            await sendAsyncMessage("admin_login_code", { code: adminCode });
            showNotification(i18n.t('admin.login_as_done'), "success");
        } catch (err) {
            showNotification(String(err?.message || i18n.t('admin.login_as_failed')), "error");
        }
    }

    const MapRenderer = (function () {
        const CFG = {
            NEUTRAL_COLOR: '#555',
            COARSE_THRESHOLD: 1.15,
            COARSE_STEP_FACTOR: 0.58,
            DETAIL_THRESHOLD: 1,
            OUTLINE_RATIO: 0.0234,
            OUTLINE_SOURCE_MAX: 256
        };

        const SEL_COLORS = {
            attack: 'rgba(255, 0, 0, 0.7)',
            move: 'rgba(0, 0, 255, 0.7)',
            selected: 'rgba(0, 255, 255, 0.8)',
            frame: 'rgba(0, 0, 0, 0.85)'
        };

        const unitImages = new Map();
        const buildImages = new Map();
        const outlineCache = new WeakMap();
        const numStrings = [];
        const timeStrings = new Map();
        const cityNames = new Map();

        const bgBatch = { map: new Map(), active: [] };
        const borderBatch = { map: new Map(), active: [] };
        const selBatch = { map: new Map(), active: [] };
        const images_ = [];
        const unitImgs = [];
        const iconImgs = [];
        const defIcons = [];
        const buildLocks = [];
        const unitLocks = [];
        const texts = { city: [], defense: [], unit: [], warning: [], timerBuild: [], timerUnit: [] };
        const TEXT_NAMES = ['defense', 'unit', 'warning', 'timerBuild', 'timerUnit', 'city'];

        let textStyles = null;
        let stylesPixelSize = -1;
        let P = 0;
        let frameTime = 0;
        let borderWidth = 1;
        let nextTimerUpdate = Infinity;
        let myId = null;
        let selection = null;
        let isPixel = false;
        let emojiIcons = {};
        let lastRenderAt = 0;
        const depleteIds = { logger: -1, quarry: -1, metallurgical: -1, gold: -1 };

        function numStr(n) {
            return numStrings[n] || (numStrings[n] = String(n));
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
            const map = batch.map;
            const active = batch.active;
            for (let i = 0; i < active.length; i++) {
                const color = active[i];
                const arr = map.get(color);
                ctx.fillStyle = color;
                for (let j = 0; j < arr.length; j += 4) ctx.fillRect(arr[j], arr[j + 1], arr[j + 2], arr[j + 3]);
            }
        }

        function clearRects(batch) {
            const map = batch.map;
            const active = batch.active;
            for (let i = 0; i < active.length; i++) map.get(active[i]).length = 0;
            active.length = 0;
        }

        function addBorder(batch, color, px, py, w) {
            pushRect(batch, color, px, py, P, w);
            pushRect(batch, color, px, py + P - w, P, w);
            pushRect(batch, color, px, py + w, w, P - w * 2);
            pushRect(batch, color, px + P - w, py + w, w, P - w * 2);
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

        function buildTextStyles(p) {
            stylesPixelSize = p;
            textStyles = {
                city: { font: `${p / 3}px "JetBrains Mono", monospace`, align: 'center', base: 'alphabetic', fill: '#fff' },
                defense: { font: `${p / 4}px Arial`, align: 'right', base: 'top', fill: '#fff', stroke: 'rgba(0,0,0,.8)', width: 2 },
                unit: { font: `bold ${p / 3}px Arial`, align: 'center', base: 'middle', fill: '#fff', stroke: '#000', width: 2 },
                warning: { font: `bold ${p / 2}px Arial`, align: 'center', base: 'middle', fill: '#f44' },
                timerBuild: { font: `bold ${p / 4.5}px "JetBrains Mono", monospace`, align: 'center', base: 'middle', fill: '#ffffff', stroke: '#000', width: 1.5 },
                timerUnit: { font: `bold ${p / 4.5}px "JetBrains Mono", monospace`, align: 'center', base: 'middle', fill: '#4fc3f7', stroke: '#000', width: 1.5 }
            };
        }

        function clearBatches() {
            clearRects(bgBatch);
            clearRects(borderBatch);
            clearRects(selBatch);
            images_.length = 0;
            unitImgs.length = 0;
            iconImgs.length = 0;
            defIcons.length = 0;
            buildLocks.length = 0;
            unitLocks.length = 0;
            for (let i = 0; i < TEXT_NAMES.length; i++) texts[TEXT_NAMES[i]].length = 0;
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
                const level = cell.build_level || 1;
                let img = null;
                if (states.build?.id_type) {
                    const key = buildType * 100 + level;
                    img = buildImages.get(key);
                    if (img === undefined) {
                        const name = getStateValue(states.build.id_type, buildType);
                        img = name ? cellImageSource()[name + level] || null : null;
                        buildImages.set(key, img);
                    }
                }
                if (img) images_.push(img, px, py, P, P);
                if (cell.city_name) {
                    let name = cityNames.get(cell.city_name);
                    if (name === undefined) {
                        if (cityNames.size > 500) cityNames.clear();
                        name = sanitizeAndDisplay(String(cell.city_name));
                        cityNames.set(cell.city_name, name);
                    }
                    const nl = name.indexOf('\n');
                    if (nl === -1) {
                        texts.city.push(name, px + P / 2, py - P / 4);
                    } else {
                        texts.city.push(name.slice(0, nl), px + P / 2, py - P / 4);
                        texts.city.push(name.slice(nl + 1), px + P / 2, py - P / 4 + P / 4);
                    }
                }
            }

            const armyType = cell.army_type;
            const hasArmy = armyType != null && cell.army_count > 0;
            if (hasArmy) {
                let unitImg = null;
                if (states.unit?.id_type) {
                    unitImg = unitImages.get(armyType);
                    if (unitImg === undefined) {
                        const name = getStateValue(states.unit.id_type, armyType);
                        unitImg = name ? cellImageSource()[name + '.png'] || null : null;
                        unitImages.set(armyType, unitImg);
                    }
                }
                if (unitImg) {
                    const armyColor = cell.army_color;
                    if (detailed && armyColor) {
                        let cached = outlineCache.get(unitImg);
                        if (!cached) {
                            const w = unitImg.naturalWidth || unitImg.width;
                            const h = unitImg.naturalHeight || unitImg.height;
                            const maxSide = Math.max(w, h);
                            const k = maxSide > CFG.OUTLINE_SOURCE_MAX ? CFG.OUTLINE_SOURCE_MAX / maxSide : 1;
                            const sw = Math.max(1, Math.round(w * k));
                            const sh = Math.max(1, Math.round(h * k));
                            const small = document.createElement('canvas');
                            small.width = sw;
                            small.height = sh;
                            small.getContext('2d').drawImage(unitImg, 0, 0, sw, sh);
                            const padX = Math.max(1, Math.round(sw * CFG.OUTLINE_RATIO));
                            const padY = Math.max(1, Math.round(sh * CFG.OUTLINE_RATIO));
                            const mid = document.createElement('canvas');
                            mid.width = sw + padX * 2;
                            mid.height = sh;
                            const mc = mid.getContext('2d');
                            for (let dx = -padX; dx <= padX; dx++) mc.drawImage(small, dx + padX, 0);
                            const outline = document.createElement('canvas');
                            outline.width = sw + padX * 2;
                            outline.height = sh + padY * 2;
                            const oc = outline.getContext('2d');
                            for (let dy = -padY; dy <= padY; dy++) oc.drawImage(mid, 0, dy + padY);
                            cached = { source: small, outline: outline, padX: padX, padY: padY, sw: sw, sh: sh, colors: new Map() };
                            outlineCache.set(unitImg, cached);
                        }
                        let rec = cached.colors.get(armyColor);
                        if (!rec) {
                            const canvas = document.createElement('canvas');
                            canvas.width = cached.outline.width;
                            canvas.height = cached.outline.height;
                            const c = canvas.getContext('2d');
                            c.drawImage(cached.outline, 0, 0);
                            c.globalCompositeOperation = 'source-in';
                            c.fillStyle = armyColor;
                            c.fillRect(0, 0, canvas.width, canvas.height);
                            c.globalCompositeOperation = 'source-over';
                            c.drawImage(cached.source, cached.padX, cached.padY);
                            rec = { canvas: canvas, offX: cached.padX / cached.sw, offY: cached.padY / cached.sh };
                            cached.colors.set(armyColor, rec);
                        }
                        const offX = rec.offX * P;
                        const offY = rec.offY * P;
                        unitImgs.push(rec.canvas, px - offX, py - offY, P + offX * 2, P + offY * 2);
                    } else {
                        unitImgs.push(unitImg, px, py, P, P);
                    }
                }
                if (detailed) texts.unit.push(numStr(cell.army_count), px + P / 2, py + P * 0.78);
            }

            if (!detailed) return;

            if (buildType != null) {
                let depleted = false;
                if (buildType === depleteIds.logger) depleted = cell.wood <= 0;
                else if (buildType === depleteIds.quarry) depleted = cell.stone <= 0;
                else if (buildType === depleteIds.metallurgical) depleted = cell.iron <= 0;
                else if (buildType === depleteIds.gold) depleted = cell.gold <= 0;

                if (depleted) {
                    if (emojiIcons.error) {
                        const s = P * 0.6;
                        iconImgs.push(emojiIcons.error, px + (P - s) / 2, py + (P - s) / 2, s, s);
                    } else {
                        texts.warning.push('❗', px + P / 2, py + P / 2);
                    }
                }
            }

            if (selection && selection.attackSet.has(x + ':' + y)) {
                let defense = 1;
                if (buildType != null && !(typeof cell.build_timer === 'number' && cell.build_timer > frameTime / 1000)) {
                    const levels = getStateValue(states.build?.defend, buildType);
                    defense = 1 + (getStateValue(levels, cell.build_level || 1) || 0);
                }
                if (emojiIcons.shield) {
                    const s = P * 0.5;
                    defIcons.push(emojiIcons.shield, px + P - s, py, s, s);
                    texts.defense.push(numStr(defense), px + P - 2, py + 2);
                } else {
                    texts.defense.push('🛡️' + defense, px + P - 2, py + 2);
                }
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

        function collectSelection(minX, minY, maxX, maxY) {
            if (!selection) return;
            const s = camera.scale;
            const frame = Math.max(1, 2.5 / s);

            const moves = selection.moves;
            if (moves && moves.length) {
                const width = Math.min(Math.max(2, 3 / s), P * 0.35);
                const outer = Math.min(width + frame, P * 0.45);
                for (let i = 0, len = moves.length; i < len; i += 2) {
                    const x = moves[i];
                    const y = moves[i + 1];
                    if (x < minX || x > maxX || y < minY || y > maxY) continue;
                    addBorder(selBatch, SEL_COLORS.frame, x * P, y * P, outer);
                    addBorder(selBatch, SEL_COLORS.move, x * P, y * P, width);
                }
            }

            const attacks = selection.attacks;
            if (attacks && attacks.length) {
                const width = Math.min(Math.max(2, 4 / s), P * 0.35);
                const outer = Math.min(width + frame, P * 0.45);
                for (let i = 0, len = attacks.length; i < len; i += 2) {
                    const x = attacks[i];
                    const y = attacks[i + 1];
                    if (x < minX || x > maxX || y < minY || y > maxY) continue;
                    addBorder(selBatch, SEL_COLORS.frame, x * P, y * P, outer);
                    addBorder(selBatch, SEL_COLORS.attack, x * P, y * P, width);
                }
            }

            if (selection.x >= minX && selection.x <= maxX && selection.y >= minY && selection.y <= maxY) {
                addBorder(selBatch, SEL_COLORS.selected, selection.x * P, selection.y * P, Math.max(2, 4 / s));
            }
        }

        function flushBatches() {
            flushRects(bgBatch);
            drawImages(images_);

            if (buildLocks.length) {
                ctx.fillStyle = 'rgba(3, 2, 0, 0.6)';
                for (let i = 0; i < buildLocks.length; i += 2) ctx.fillRect(buildLocks[i], buildLocks[i + 1], P, P);
            }

            flushRects(borderBatch);

            drawImages(unitImgs);

            if (unitLocks.length) {
                ctx.fillStyle = 'rgba(0,30,110,.5)';
                for (let i = 0; i < unitLocks.length; i += 2) ctx.fillRect(unitLocks[i], unitLocks[i + 1], P, P);
            }

            drawImages(iconImgs);

            flushRects(selBatch);

            drawImages(defIcons);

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

            P = PIXEL_SIZE;
            frameTime = wallTime;
            myId = userData.id;
            selection = selectUnit;
            emojiIcons = isPixel ? emojiSprites.low : emojiSprites.high;
            borderWidth = Math.max(0.7, 3 / camera.scale);
            if (stylesPixelSize !== P) buildTextStyles(P);

            const typeIds = states.build?.type_id;
            if (typeIds) {
                depleteIds.logger = getStateValue(typeIds, 'logger');
                depleteIds.quarry = getStateValue(typeIds, 'quarry');
                depleteIds.metallurgical = getStateValue(typeIds, 'metallurgical');
                depleteIds.gold = getStateValue(typeIds, 'gold');
            }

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
        const FORCE_REDRAW_INTERVAL = 10000;
        let then = performance.now();
        let fpsTime = then;
        let frames = 0;
        let lastGraphics = null;
        let lastPixelSize = -1;

        function frame() {
            requestAnimationFrame(frame);

            const now = performance.now();
            frames++;
            if (now - fpsTime >= 1000) {
                const fps = Math.round(frames * 1000 / (now - fpsTime));
                if (fpsCounter) {
                    fpsCounter.textContent = fps;
                    fpsCounter.style.color = fps >= 55 ? '#4CAF50' : fps >= 30 ? '#FFC107' : '#F44336';
                }
                fpsTime = now;
                frames = 0;
            }

            const interval = gameSettings.fpsInterval || 1000 / 60;
            const elapsed = now - then;
            if (elapsed < interval - 1) return;
            then = now - (elapsed % interval);

            if (keys.ArrowLeft) camera.x += CAMERA_SPEED;
            if (keys.ArrowRight) camera.x -= CAMERA_SPEED;
            if (keys.ArrowUp) camera.y += CAMERA_SPEED;
            if (keys.ArrowDown) camera.y -= CAMERA_SPEED;
            if (keys.ArrowLeft || keys.ArrowRight || keys.ArrowUp || keys.ArrowDown) sendCameraUpdate();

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

        function warmUp(time) {
            for (let i = 0; i < 3; i++) render(time);
        }

        function renderFrame(wallTime) {
            isPixel = gameSettings.graphics === 'pixel';
            if (lastGraphics === null) {
                lastGraphics = gameSettings.graphics;
                lastPixelSize = PIXEL_SIZE;
            }
            render(wallTime);
            warmUp(wallTime);
        }

        function startLoop() {
            requestAnimationFrame(frame);
        }

        return {
            renderFrame: renderFrame,
            start: startLoop
        };
    })();

    function awaitInitialChunks() {
        return new Promise(function (resolve) {
            const timeoutId = setTimeout(function () {
                initialChunksResolve = null;
                resolve();
            }, 3000);
            initialChunksResolve = function () {
                clearTimeout(timeoutId);
                initialChunksResolve = null;
                resolve();
            };
        });
    }

    const startGame = async function () {
        const overlay = document.createElement('div');
        overlay.id = 'searching-overlay';
        overlay.innerHTML = `
        <div style="position:fixed;top:0;left:0;width:100%;height:100%;background:rgba(0,0,0,0.8);z-index:var(--z-loading);display:flex;justify-content:center;align-items:center;flex-direction:column;color:white;font-family:Arial,sans-serif;">
            <div id="loading-status" style="font-size:24px;margin-bottom:20px;text-align:center;">${i18n.t('game.loading')}</div>
            <div style="width:40px;height:40px;border:4px solid #fff;border-top:4px solid transparent;border-radius:50%;animation:spin 1s linear infinite;"></div>
        </div>
        <style>
            @keyframes spin {
                0% { transform: rotate(0deg); }
                100% { transform: rotate(360deg); }
            }
        </style>
        `;
        document.body.appendChild(overlay);

        const statusEl = document.getElementById('loading-status');
        const updateStatus = (text) => {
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

        updateStatus(i18n.t('game.loading_chat'));
        await initChat();

        updateStatus(i18n.t('game.loading_game'));
        states = (await sendAsyncMessage("default_states")).data;
        console.log(states);
        updateStats(userData, states);

        let capitalX = userData ? userData.capital_X : undefined;
        let capitalY = userData ? userData.capital_Y : undefined;
        if (typeof capitalX !== 'number' || typeof capitalY !== 'number') {
            updateStatus(i18n.t('game.loading_spawn'));
            const spawnResponse = await sendAsyncMessage("user_spawn", { language: i18n.lang });
            if (
                spawnResponse && spawnResponse.data &&
                typeof spawnResponse.data.x === 'number' && typeof spawnResponse.data.y === 'number'
            ) {
                capitalX = spawnResponse.data.x;
                capitalY = spawnResponse.data.y;
            } else {
                console.error("Failed to spawn user:", spawnResponse);
            }
        }

        updateStatus(i18n.t('game.loading_capital'));
        window.addEventListener('resize', onWindowResize);
        resizeCanvas();

        camera.x = canvas.width / 2 - capitalX * PIXEL_SIZE * camera.scale;
        camera.y = canvas.height / 2 - capitalY * PIXEL_SIZE * camera.scale;
        sendCameraUpdate(true);

        updateStatus(i18n.t('game.loading_map'));
        await awaitInitialChunks();

        MapRenderer.renderFrame(Date.now());

        overlay.remove();
        showNotification(i18n.t('game.welcome'));
    };

    await startGame();

    refreshBadge();

    MapRenderer.start();
});