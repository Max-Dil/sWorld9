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
    WORLD_SIZE,
    CELL_ENERGY_COST,
    CELL_CAPTURED_ENERGY_COST,
    CELL_REMOVE_COOLDOWN,
    CAPITAL_ZONE_RADIUS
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
import { openMail, onMailNew, onMailEdited, onMailDeleted, onAiChunk, onAiDone, onAiTruncated, refreshBadge } from '/js/game/mail.js';
import { initAiStates, setUserPremium } from '/js/game/ai.js';
import { openLeaders, setLeadersServerId } from '/js/game/liders.js';
import { openVassals } from '/js/game/vassals.js';
import { openMarket } from '/js/game/market.js';
import { openPacts } from '/js/game/pacts.js';
import { openClans } from '/js/game/clans.js';
import { openQuests, onQuestPush } from '/js/game/quests.js';
import { initChat, onChatPush, onChatPurge } from '/js/game/chat.js';
import { setServerTime, serverNowMs, serverNowSec } from '/js/game/server_time.js';
import { initTutorial, tutorialEvent, openTutorialPanel } from '/js/game/tutorial.js';
import { openPremiumAd } from '/js/game/premium.js';
import { playSfx, playStinger, playWorldSound, setWarMode } from '/js/game/audio.js';

replaceNativeDialogs();

document.addEventListener('DOMContentLoaded', async function () {
    const cellImageSource = () => gameSettings.graphics === 'pixel' ? low32images : images;

    const canvas = document.getElementById('game');
    const ctx = canvas.getContext('2d');
    ctx.imageSmoothingEnabled = false;
    ctx.mozImageSmoothingEnabled = false;
    ctx.webkitImageSmoothingEnabled = false;
    ctx.msImageSmoothingEnabled = false;

    const grid = { _rowCounts: {} };
    const capitals = new Map();
    let capitalsNeedScan = false;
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
    let isPanning = false;
    let isPinching = false;
    let tapValid = false;
    let dragStartX = 0;
    let dragStartY = 0;
    let dragCameraX = 0;
    let dragCameraY = 0;
    let tapStartX = 0;
    let tapStartY = 0;
    let initialPinchDistance = 0;
    let initialScale = 1;
    let initialChunksResolve = null;
    let guestInfoResolve = null;
    let isGuest = false;
    let guestViewX = WORLD_SIZE / 2;
    let guestViewY = WORLD_SIZE / 2;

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

    function getCapitalTypeId() {
        return states.build?.type_id ? getStateValue(states.build.type_id, 'capital') : undefined;
    }

    function registerCapital(x, y, userId, color) {
        let row = capitals.get(y);
        if (!row) {
            row = new Map();
            capitals.set(y, row);
        }
        const info = row.get(x);
        if (info) {
            info.user_id = userId;
            info.color = color;
            return;
        }
        row.set(x, { user_id: userId, color: color });
    }

    function unregisterCapital(x, y) {
        const row = capitals.get(y);
        if (!row) return;
        row.delete(x);
        if (row.size === 0) capitals.delete(y);
    }

    function scanCapitals() {
        const capitalType = getCapitalTypeId();
        if (typeof capitalType !== 'number') return false;
        capitals.clear();
        for (const yKey in grid) {
            if (yKey === '_rowCounts') continue;
            const row = grid[yKey];
            const y = Number(yKey);
            for (const xKey in row) {
                const cell = row[xKey];
                if (cell.build_type === capitalType) {
                    registerCapital(Number(xKey), y, cell.user_id, cell.user_color);
                }
            }
        }
        return true;
    }

    function findForeignCapitalZone(userId, x, y) {
        const radius = CAPITAL_ZONE_RADIUS;
        const radiusSq = radius * radius;
        for (let cy = y - radius; cy <= y + radius; cy++) {
            const row = capitals.get(cy);
            if (!row) continue;
            const dy = cy - y;
            const dySq = dy * dy;
            for (const [cx, info] of row) {
                const dx = cx - x;
                if (dx * dx + dySq <= radiusSq && info.user_id !== userId) return true;
            }
        }
        return false;
    }

    function addCell(x, y, cellData) {
        if (!grid[y]) {
            grid[y] = {};
            grid._rowCounts[y] = 0;
        }
        const previous = grid[y][x];
        const capitalType = getCapitalTypeId();
        if (typeof capitalType !== 'number') {
            capitalsNeedScan = true;
        } else if (previous && previous.build_type === capitalType) {
            unregisterCapital(x, y);
        }
        if (!previous) grid._rowCounts[y]++;
        grid[y][x] = cellData;
        if (typeof capitalType === 'number' && cellData.build_type === capitalType) {
            registerCapital(x, y, cellData.user_id, cellData.user_color);
        }
    }

    function deleteCell(x, y) {
        if (!grid[y] || !grid[y][x]) return;
        const old = grid[y][x];
        const capitalType = getCapitalTypeId();
        if (typeof capitalType === 'number' && old.build_type === capitalType) unregisterCapital(x, y);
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
                setUserPremium(userData.is_premium);
                updateStats(userData, states);
            }
        });
    }

    async function refreshUserData() {
        const response = await sendAsyncMessage("user_get_data");
        userData = response.data;
        setUserPremium(userData.is_premium);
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

    function playSound(name, volume = 0.6) {
        playWorldSound(name, volume);
    }

    function getVolumeByDistance(attackX, attackY) {
        const screenX = (attackX + 0.5) * PIXEL_SIZE * camera.scale + camera.x;
        const screenY = (attackY + 0.5) * PIXEL_SIZE * camera.scale + camera.y;
        const distance = Math.hypot(
            screenX - canvas.width / 2,
            screenY - canvas.height / 2
        );
        const maxDistance = Math.max(canvas.width, canvas.height) * 1.5;
        const t = Math.min(1, distance / maxDistance);
        return Math.max(0.15, 1 - t * t);
    }

    function spawnAttackEffect(x, y, tx, ty, unitName, volume) {
        if (unitName && hasUnitAbility(getStateValue(states.unit?.type_id, unitName), 'nuclear')) {
            Particles.createParticles(x, y, 15, 'red', 1, 'bullet', tx, ty);
            Particles.createParticles(tx, ty, undefined, 'red', 30);
            playSound('nuclear', volume);
            return;
        }
        switch (unitName) {
            case 'unit':
                Particles.createParticles(x, y, undefined, 'yellow', 1, 'bullet', tx, ty);
                Particles.createParticles(tx, ty, undefined, 'orange', 8);
                playSound('unit', volume);
                break;
            case 'tank':
                Particles.createParticles(x, y, 10, 'green', 1, 'bullet', tx, ty);
                Particles.createParticles(tx, ty, undefined, 'orange', 10);
                playSound('tank', volume);
                break;
            case 'artillery':
                Particles.createParticles(x, y, 10, 'green', 1, 'bullet', tx, ty);
                Particles.createParticles(tx, ty, undefined, 'red', 20);
                playSound('artillery', volume);
                break;
            default:
                Particles.createParticles(x, y, undefined, 'yellow', 1, 'bullet', tx, ty);
                Particles.createParticles(tx, ty, undefined, 'orange', 8);
                playSound('unit', volume);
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
        const remaining = CELL_REMOVE_COOLDOWN - (serverNowSec() - last);
        return remaining > 0 ? remaining : 0;
    }

    function getCellUnitTimerRemaining(cell) {
        if (typeof cell?.unit_timer !== 'number' || cell.unit_timer <= 0) return 0;
        const remaining = cell.unit_timer - serverNowSec();
        return remaining > 0 ? remaining : 0;
    }

    function getCellBuildTimerRemaining(cell) {
        if (typeof cell?.build_timer !== 'number' || cell.build_timer <= 0) return 0;
        const remaining = cell.build_timer - serverNowSec();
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
        data.can_split = cell.army_id === userData.id && cell.army_type != null && cell.army_count > 0;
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
        data.can_recruit = own && !!unitTypes
            && (unitTypes instanceof Map ? unitTypes.size > 0 : Object.keys(unitTypes).length > 0);
        return data;
    }

    async function confirmCellBuy(x, y, cellPrice, fromCaptured) {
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

        if (fromCaptured) {
            const word = i18n.t('grid.buy_captured_word');
            rows.push({ label: i18n.t('grid.buy_energy'), value: String(CELL_CAPTURED_ENERGY_COST) });
            const confirmed = await dialogs.prompt({
                title: i18n.t('grid.buy_captured_title'),
                message: i18n.t('grid.buy_captured_message', { x: x, y: y, energy: CELL_CAPTURED_ENERGY_COST, word: word }),
                rows,
                tone: 'danger',
                confirmText: i18n.t('grid.buy_action'),
                placeholder: word,
                cost: CELL_CAPTURED_ENERGY_COST,
                validate: value => value.toLowerCase() === word.toLowerCase() ? null : i18n.t('grid.buy_captured_error', { word: word })
            });
            if (!confirmed) return;
        } else {
            const confirmed = await dialogs.confirm({
                title: i18n.t('grid.buy_title'),
                message: i18n.t('grid.buy_message', { x: x, y: y }),
                rows,
                tone: 'info',
                confirmText: i18n.t('grid.buy_action'),
                cost: CELL_ENERGY_COST,
            });
            if (!confirmed) return;
        }

        sendCallbackMessage("grid_cell_buy", function (buyErr) {
            if (buyErr) {
                showNotification(buyErr?.message || i18n.t('grid.buy_error'), "error");
                return;
            }
            showNotification(i18n.t('grid.buy_success'), 'success', { silent: true });
            playStinger('stg_cell_captured');
            tutorialEvent('cell_buy');
            sendMessage("user_get_data");
        }, { x: x, y: y });
    }

    function handleTap(clientX, clientY) {
        if (isGuest) return;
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
                                console.error('[client/js/pages/game.js] grid_unit_move:', err, { x: sx, y: sy, tx: pixelX, ty: pixelY });
                                showNotification(err?.message || i18n.t('unit.move_failed'), "error");
                                return;
                            }
                            showNotification(i18n.t('unit.move_success'), "success");
                            tutorialEvent('unit_move');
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
                        playStinger('stg_attack_send');
                        setWarMode(true);
                        sendCallbackMessage("grid_unit_attack", function (err, response) {
                            if (err) {
                                console.error('[client/js/pages/game.js] grid_unit_attack:', err, { x: sx, y: sy, tx: pixelX, ty: pixelY });
                                showNotification(err?.message || i18n.t('unit.attack_failed'), "error");
                                return;
                            }
                            const outcome = response?.data;
                            if (outcome?.cell_removed) {
                                showNotification(i18n.t('unit.attack_destroyed'), "success", { silent: true });
                                playStinger('stg_victory');
                            } else if (outcome?.captured) {
                                showNotification(i18n.t('unit.attack_captured'), "success", { silent: true });
                                playStinger('stg_cell_captured');
                            } else {
                                showNotification(i18n.t('unit.attack_success'), "success", { silent: true });
                                playStinger('stg_battle_hit');
                            }
                            tutorialEvent('unit_attack');
                            sendMessage("user_get_data");
                        }, { x: sx, y: sy, tx: pixelX, ty: pixelY });
                        return;
                    }
                }
            }

            if (cell.army_id === userData.id && cell.army_count > 0) {
                const nowSec = serverNowSec();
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
                playSfx('sfx_select');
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
        let isAdjacentToCaptured = false;
        for (const dir of directions) {
            const neighbor = grid[pixelY + dir.dy]?.[pixelX + dir.dx];
            if (!neighbor) continue;
            if (neighbor.user_id === userData.id) {
                isAdjacentToPlayer = true;
            } else if (neighbor.invader_id === userData.id) {
                isAdjacentToCaptured = true;
            }
        }
        if (!isAdjacentToPlayer && !isAdjacentToCaptured) return;

        if (findForeignCapitalZone(userData.id, pixelX, pixelY)) {
            showNotification(i18n.t('grid.capital_zone'), "error");
            return;
        }

        const cellPrice = getPrice(states, userData, grid, { kind: 'cell', x: pixelX, y: pixelY });

        if (!cellPrice) {
            showNotification(i18n.t('grid.price_failed'), "error");
            return;
        }

        confirmCellBuy(pixelX, pixelY, cellPrice, !isAdjacentToPlayer);
    }

    canvas.addEventListener('mousedown', (e) => {
        tapStartX = e.clientX;
        tapStartY = e.clientY;
        isDragging = true;
        isPanning = false;
        tapValid = true;
        dragStartX = e.clientX;
        dragStartY = e.clientY;
        dragCameraX = camera.x;
        dragCameraY = camera.y;
    });

    canvas.addEventListener('mousemove', (e) => {
        if (!isDragging) return;
        if (!isPanning) {
            if (Math.abs(e.clientX - tapStartX) < TAP_THRESHOLD && Math.abs(e.clientY - tapStartY) < TAP_THRESHOLD) return;
            isPanning = true;
        }
        camera.x = dragCameraX + (e.clientX - dragStartX);
        camera.y = dragCameraY + (e.clientY - dragStartY);
        clearTimeout(longPressTimeout);
        longPressTimeout = null;
        sendCameraUpdate();
    });

    canvas.addEventListener('mouseup', () => {
        if (tapValid && !isPanning) {
            handleTap(tapStartX, tapStartY);
        }
        clearTimeout(longPressTimeout);
        longPressTimeout = null;
        isDragging = false;
        isPanning = false;
        tapValid = false;
    });

    canvas.addEventListener('mouseleave', () => {
        clearTimeout(longPressTimeout);
        longPressTimeout = null;
        isDragging = false;
        isPanning = false;
        tapValid = false;
    });

    canvas.addEventListener('touchstart', (e) => {
        e.preventDefault();
        if (e.touches.length === 1) {
            const touch = e.touches[0];
            tapStartX = touch.clientX;
            tapStartY = touch.clientY;
            isDragging = true;
            isPanning = false;
            tapValid = true;
            dragStartX = touch.clientX;
            dragStartY = touch.clientY;
            dragCameraX = camera.x;
            dragCameraY = camera.y;
        } else if (e.touches.length === 2) {
            isDragging = false;
            isPanning = false;
            tapValid = false;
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
            if (!isPanning) {
                if (tapValid
                    && Math.abs(touch.clientX - tapStartX) < TAP_THRESHOLD
                    && Math.abs(touch.clientY - tapStartY) < TAP_THRESHOLD) return;
                isPanning = true;
            }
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
        if (e.changedTouches.length === 1 && !isPinching && tapValid && !isPanning) {
            handleTap(tapStartX, tapStartY);
        }
        clearTimeout(longPressTimeout);
        longPressTimeout = null;
        if (e.touches.length < 2) isPinching = false;
        if (e.touches.length === 0) {
            isDragging = false;
            isPanning = false;
            tapValid = false;
        } else if (e.touches.length === 1) {
            const touch = e.touches[0];
            isDragging = true;
            isPanning = false;
            dragStartX = touch.clientX;
            dragStartY = touch.clientY;
            dragCameraX = camera.x;
            dragCameraY = camera.y;
        }
    });

    canvas.addEventListener('touchcancel', () => {
        clearTimeout(longPressTimeout);
        longPressTimeout = null;
        isPinching = false;
        isDragging = false;
        isPanning = false;
        tapValid = false;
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

    const tutorialBtn = document.getElementById('btn-tutorial');
    if (tutorialBtn) {
        tutorialBtn.addEventListener('click', function () {
            openTutorialPanel();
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

    const premiumBtn = document.getElementById('btn-premium');
    if (premiumBtn) {
        premiumBtn.addEventListener('click', function () {
            if (isGuest) return;
            openPremiumAd();
            const moreMenu = document.getElementById('dropdown-more');
            if (moreMenu) moreMenu.classList.remove('active');
        });
    }

    const mailBtn = document.getElementById('btn-info');
    if (mailBtn) {
        mailBtn.addEventListener('click', function () {
            tutorialEvent('mail_open');
            openMail();
        });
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

    const inviteToken = new URLSearchParams(window.location.search).get('invite');
    if (inviteToken) {
        const url = new URL(window.location.href);
        url.searchParams.delete('invite');
        history.replaceState(null, '', url.pathname + url.search);
    }

    try {
        await connectWebSocket(function (data) {
            switch (data.type) {
                case "user_get_data":
                    if (data.data) {
                        userData = data.data;
                        setUserPremium(userData.is_premium);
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

                case "user_color": {
                    const info = data.data || {};
                    if (typeof info.user_id !== 'number' || typeof info.color !== 'string') break;
                    for (const yKey in grid) {
                        if (yKey === '_rowCounts') continue;
                        const row = grid[yKey];
                        for (const xKey in row) {
                            const cell = row[xKey];
                            if (cell.user_id === info.user_id) cell.user_color = info.color;
                            if (cell.invader_id === info.user_id) cell.invader_color = info.color;
                            if (cell.army_id === info.user_id) cell.army_color = info.color;
                        }
                    }
                    for (const row of capitals.values()) {
                        for (const capital of row.values()) {
                            if (capital.user_id === info.user_id) capital.color = info.color;
                        }
                    }
                    if (userData && userData.id === info.user_id) userData.color = info.color;
                    renderCache.needsRedraw = true;
                    break;
                }

                case "cell_remove": {
                    const removed = data.data;
                    const removedCell = grid[removed.y]?.[removed.x];
                    const wasMine = !!removedCell && removedCell.user_id === userData.id;
                    deleteCell(removed.x, removed.y);
                    if (wasMine) {
                        setWarMode(true);
                        playStinger('stg_cell_lost');
                    }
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
                    const targetCell = grid[attackData.ty]?.[attackData.tx];
                    const isMine = !!targetCell && (targetCell.user_id === userData.id || targetCell.army_id === userData.id);
                    if (isMine) {
                        setWarMode(true);
                        playStinger('stg_damage_taken');
                    } else if (volume > 0.4) {
                        playStinger('stg_battle_hit');
                    }
                    renderCache.needsRedraw = true;
                    break;
                }

                case "tick_info":
                    isGuest = data.guest === true;
                    document.body.classList.toggle('guest', isGuest);
                    if (typeof data.view_x === 'number') guestViewX = data.view_x;
                    if (typeof data.view_y === 'number') guestViewY = data.view_y;
                    setServerTime(data.server_time);
                    setMoveTimer(data.last_move, data.move_duration);
                    setLeadersServerId(data.server_id);
                    if (guestInfoResolve) {
                        guestInfoResolve();
                        guestInfoResolve = null;
                    }
                    break;

                case "tick_sync":
                    setServerTime(data.server_time);
                    setMoveTimer(data.last_move, data.move_duration);
                    break;

                case "admin_notify":
                    showNotification(String(data.data || i18n.t('admin.notify_received')), "warning");
                    break;

                case "mail_new":
                    onMailNew(data.data);
                    break;

                case "mail_edited":
                    onMailEdited(data.data);
                    break;

                case "mail_deleted":
                    onMailDeleted(data.data);
                    break;

                case "ai_chunk":
                    onAiChunk(data.data);
                    break;

                case "ai_done":
                    onAiDone(data.data);
                    break;

                case "ai_truncated":
                    onAiTruncated(data.data);
                    break;

                case "chat_message":
                    onChatPush(data.data, false);
                    break;

                case "chat_system":
                    onChatPush(data.data, true);
                    break;

                case "chat_purge":
                    onChatPurge(data.data);
                    break;

                case "quest_completed":
                    onQuestPush();
                    tutorialEvent('quest_done');
                    showNotification(i18n.t('quests.completed'), "success", { silent: true });
                    playStinger('eco_milestone');
                    break;

                case "quests_update":
                    onQuestPush();
                    playSfx('sfx_progress');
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
            console.error('[game/client/js/pages/game.js] Error:', err);
            showNotification(String(err?.message || i18n.t('admin.login_as_failed')), "error");
        }
    }

    if (inviteToken) {
        try {
            const response = await sendAsyncMessage("clans_invite_join", { token: inviteToken });
            const clanName = response && response.data ? String(response.data) : '';
            showNotification(i18n.t('clans.invite_joined', { name: clanName }), 'success', { silent: true });
            playStinger('stg_claim');
            await refreshUserData();
        } catch (err) {
            console.error('[game/client/js/pages/game.js] Error:', err);
            showNotification(String(err?.message || i18n.t('clans.invite_failed')), "error");
        }
    }

    const MapRenderer = (function () {
        const CFG = {
            NEUTRAL_COLOR: '#555555',
            BORDER_COLOR: 'rgba(0, 0, 0, 0.42)',
            GRID_COLOR: 'rgba(0, 0, 0, 0.5)',
            GRID_MIN_SCALE: 0.75,
            DETAIL_THRESHOLD: 1.2,
            COARSE_THRESHOLD: 2.4,
            COARSE_STEP_FACTOR: 0.58,
            OUTLINE_RATIO: 0.032,
            OUTLINE_OUTER_RATIO: 0.018,
            OUTLINE_SOURCE_MAX: 256,
            OUTLINE_STEPS: 12,
            HATCH_PERIOD_DIV: 3
        };

        const SEL_COLORS = {
            moveFill: 'rgba(56, 189, 248, 0.22)',
            moveBorder: 'rgba(56, 189, 248, 0.9)',
            attackFill: 'rgba(248, 113, 113, 0.26)',
            attackBorder: 'rgba(239, 68, 68, 0.95)',
            selected: '#fde047',
            frame: 'rgba(0, 0, 0, 0.85)'
        };

        const BADGE_COLORS = {
            city: 'rgba(15, 23, 42, 0.72)',
            unit: 'rgba(15, 23, 42, 0.72)',
            timerBuild: 'rgba(15, 23, 42, 0.8)',
            timerUnit: 'rgba(12, 74, 110, 0.85)',
            warning: 'rgba(127, 29, 29, 0.85)'
        };

        const unitImages = new Map();
        const buildImages = new Map();
        const outlineCache = new WeakMap();
        const invaderPatterns = new Map();
        const numStrings = [];
        const timeStrings = new Map();
        const cityNames = new Map();

        let cachedMovesRef = null;
        const moveSet = new Set();

        const bgBatch = { map: new Map(), active: [] };
        const zoneList = [];
        const zoneBorderBatch = { map: new Map(), active: [] };
        const invaderBatch = { map: new Map(), active: [] };
        const invaderBuildBatch = { map: new Map(), active: [] };
        const invaderBorderBatch = { map: new Map(), active: [] };
        const borderBatch = { map: new Map(), active: [] };
        const selFillBatch = { map: new Map(), active: [] };
        const selBatch = { map: new Map(), active: [] };
        const badgeBatch = { map: new Map(), active: [] };

        const images_ = [];
        const buildConstructImgs = [];
        const unitImgs = [];
        const iconImgs = [];
        const defIcons = [];
        const unitLocks = [];
        const texts = {
            defense: [],
            unit: [],
            warning: [],
            timerBuild: [],
            timerUnit: [],
            city: [],
            cityPremium: []
        };
        const TEXT_NAMES = ['defense', 'unit', 'warning', 'timerBuild', 'timerUnit', 'city', 'cityPremium'];

        let textStyles = null;
        let stylesPixelSize = -1;
        let hatchZoomBucket = 1;
        let P = 0;
        let myId = 0;
        let frameTime = 0;
        let borderWidth = 1;
        let tileOverlap = 0;
        let nextTimerUpdate = Infinity;
        let selection = null;
        let isPixel = false;
        let emojiIcons = {};
        let lastRenderAt = 0;

        let gridVisible = false;
        let gridMinX = 0;
        let gridMinY = 0;
        let gridMaxX = 0;
        let gridMaxY = 0;

        const depleteIds = { logger: -1, quarry: -1, metallurgical: -1, gold: -1 };

        function numStr(n) {
            return numStrings[n] || (numStrings[n] = String(n));
        }

        function minutesStr(m) {
            let s = timeStrings.get(m);
            if (s === undefined) {
                const h = (m / 60) | 0;
                s = h > 0
                    ? i18n.t('game.time_hours_minutes', { h, m: m % 60 })
                    : i18n.t('game.time_minutes', { m });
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

        function flushRects(batch, alpha) {
            const map = batch.map;
            const active = batch.active;
            const prevAlpha = ctx.globalAlpha;
            if (alpha !== undefined && alpha !== 1) ctx.globalAlpha = alpha;
            for (let i = 0; i < active.length; i++) {
                const color = active[i];
                const arr = map.get(color);
                ctx.fillStyle = color;
                for (let j = 0; j < arr.length; j += 4) {
                    ctx.fillRect(arr[j], arr[j + 1], arr[j + 2], arr[j + 3]);
                }
            }
            if (alpha !== undefined && alpha !== 1) ctx.globalAlpha = prevAlpha;
        }

        function clearRects(batch) {
            const map = batch.map;
            const active = batch.active;
            for (let i = 0; i < active.length; i++) map.get(active[i]).length = 0;
            active.length = 0;
        }

        function getInvaderPattern(color) {
            let pat = invaderPatterns.get(color);
            if (pat !== undefined) return pat;
            if (invaderPatterns.size > 128) invaderPatterns.clear();

            const period = Math.max(6, P / CFG.HATCH_PERIOD_DIV);
            const hasMatrix = typeof DOMMatrix !== 'undefined';
            const size = hasMatrix
                ? Math.min(256, Math.max(16, Math.round(period * hatchZoomBucket * 2)))
                : Math.max(8, Math.round(period));

            const tile = document.createElement('canvas');
            tile.width = size;
            tile.height = size;
            const tc = tile.getContext('2d');

            tc.beginPath();
            tc.moveTo(-size * 0.5, size * 0.5);
            tc.lineTo(size * 0.5, -size * 0.5);
            tc.moveTo(-size * 0.5, size * 1.5);
            tc.lineTo(size * 1.5, -size * 0.5);
            tc.moveTo(size * 0.5, size * 1.5);
            tc.lineTo(size * 1.5, size * 0.5);

            tc.strokeStyle = 'rgba(0, 0, 0, 0.55)';
            tc.lineWidth = Math.max(2, size * 0.16);
            tc.stroke();

            tc.strokeStyle = color;
            tc.globalAlpha = 0.85;
            tc.lineWidth = Math.max(1.2, size * 0.1);
            tc.stroke();

            pat = ctx.createPattern(tile, 'repeat');
            if (pat && hasMatrix && pat.setTransform) {
                const s = period / size;
                pat.setTransform(new DOMMatrix().scale(s, s));
            }
            invaderPatterns.set(color, pat);
            return pat;
        }

        function flushInvaderPatterns(batch, alpha) {
            const map = batch.map;
            const active = batch.active;
            if (active.length === 0) return;
            const prevSmooth = ctx.imageSmoothingEnabled;
            ctx.imageSmoothingEnabled = true;
            if (alpha !== 1) ctx.globalAlpha = alpha;
            for (let i = 0; i < active.length; i++) {
                const color = active[i];
                const arr = map.get(color);
                const pat = getInvaderPattern(color);
                if (!pat) continue;
                ctx.fillStyle = pat;
                for (let j = 0; j < arr.length; j += 4) {
                    ctx.fillRect(arr[j], arr[j + 1], arr[j + 2], arr[j + 3]);
                }
            }
            if (alpha !== 1) ctx.globalAlpha = 1;
            ctx.imageSmoothingEnabled = prevSmooth;
        }

        function addCornerBrackets(batch, color, px, py, w, len) {
            pushRect(batch, color, px, py, len, w);
            pushRect(batch, color, px, py, w, len);
            pushRect(batch, color, px + P - len, py, len, w);
            pushRect(batch, color, px + P - w, py, w, len);
            pushRect(batch, color, px, py + P - w, len, w);
            pushRect(batch, color, px, py + P - len, w, len);
            pushRect(batch, color, px + P - len, py + P - w, len, w);
            pushRect(batch, color, px + P - w, py + P - len, w, len);
        }

        function addZonePerimeter(batch, color, set, x, y, w) {
            const px = x * P;
            const py = y * P;
            if (!set.has((x - 1) + ':' + y)) pushRect(batch, color, px, py, w, P);
            if (!set.has((x + 1) + ':' + y)) pushRect(batch, color, px + P - w, py, w, P);
            if (!set.has(x + ':' + (y - 1))) pushRect(batch, color, px, py, P, w);
            if (!set.has(x + ':' + (y + 1))) pushRect(batch, color, px, py + P - w, P, w);
        }

        const zoneShape = (function () {
            const radius = CAPITAL_ZONE_RADIUS;
            const radiusSq = radius * radius;
            const cells = [];
            const set = new Set();
            for (let dy = -radius; dy <= radius; dy++) {
                for (let dx = -radius; dx <= radius; dx++) {
                    if (dx * dx + dy * dy <= radiusSq) {
                        cells.push(dx, dy);
                        set.add(dx + ':' + dy);
                    }
                }
            }
            const border = [];
            for (let i = 0; i < cells.length; i += 2) {
                const dx = cells[i];
                const dy = cells[i + 1];
                if (!set.has(dx + ':' + (dy - 1))) border.push(dx, dy, 1, 0);
                if (!set.has(dx + ':' + (dy + 1))) border.push(dx, dy + 1, 1, 0);
                if (!set.has((dx - 1) + ':' + dy)) border.push(dx, dy, 0, 1);
                if (!set.has((dx + 1) + ':' + dy)) border.push(dx + 1, dy, 0, 1);
            }
            return { cells: cells, border: border };
        })();

        function collectCapitalZones(minX, minY, maxX, maxY) {
            const radius = CAPITAL_ZONE_RADIUS;
            const fromX = minX - radius;
            const toX = maxX + radius;
            const fromY = minY - radius;
            const toY = maxY + radius;
            const width = 2.5 / camera.scale;
            const half = width * 0.5;
            const border = zoneShape.border;
            for (let y = fromY; y <= toY; y++) {
                const row = capitals.get(y);
                if (!row) continue;
                for (const [x, info] of row) {
                    if (x < fromX || x > toX) continue;
                    const color = info.color || CFG.NEUTRAL_COLOR;
                    zoneList.push(x, y, color);
                    for (let i = 0; i < border.length; i += 4) {
                        const bx = (x + border[i]) * P - half;
                        const by = (y + border[i + 1]) * P - half;
                        const bw = border[i + 2];
                        const bh = border[i + 3];
                        if (bw) {
                            pushRect(zoneBorderBatch, color, bx, by, bw * P + width, width);
                        } else {
                            pushRect(zoneBorderBatch, color, bx, by, width, bh * P + width);
                        }
                    }
                }
            }
        }

        function flushCapitalZoneFills() {
            const list = zoneList;
            if (list.length === 0) return;
            const cells = zoneShape.cells;
            const prevAlpha = ctx.globalAlpha;
            ctx.globalAlpha = 0.16;
            for (let i = 0; i < list.length; i += 3) {
                const ox = list[i] * P;
                const oy = list[i + 1] * P;
                ctx.fillStyle = list[i + 2];
                ctx.beginPath();
                for (let j = 0; j < cells.length; j += 2) {
                    ctx.rect(ox + cells[j] * P, oy + cells[j + 1] * P, P, P);
                }
                ctx.fill();
            }
            ctx.globalAlpha = prevAlpha;
        }

        function drawImages(arr) {
            for (let i = 0; i < arr.length; i += 5) {
                ctx.drawImage(arr[i], arr[i + 1], arr[i + 2], arr[i + 3], arr[i + 4]);
            }
        }

        function drawGrid(minX, minY, maxX, maxY) {
            if (!gameSettings.grid || !gridVisible || camera.scale < CFG.GRID_MIN_SCALE) return;
            ctx.beginPath();
            ctx.strokeStyle = CFG.GRID_COLOR;
            ctx.lineWidth = 1 / camera.scale;
            const x0 = minX * P;
            const x1 = (maxX + 1) * P;
            const y0 = minY * P;
            const y1 = (maxY + 1) * P;
            for (let x = minX; x <= maxX + 1; x++) {
                const gx = x * P;
                ctx.moveTo(gx, y0);
                ctx.lineTo(gx, y1);
            }
            for (let y = minY; y <= maxY + 1; y++) {
                const gy = y * P;
                ctx.moveTo(x0, gy);
                ctx.lineTo(x1, gy);
            }
            ctx.stroke();
        }

        function lockLabel(timer) {
            const remaining = timer * 1000 - serverNowMs();
            if (remaining <= 0) return '';
            const minutes = Math.ceil(remaining / 60000);
            const next = Date.now() + remaining - (minutes - 1) * 60000;
            if (next < nextTimerUpdate) nextTimerUpdate = next;
            return minutesStr(minutes);
        }

        function buildTextStyles(p) {
            stylesPixelSize = p;
            cityNames.clear();
            invaderPatterns.clear();
            textStyles = {
                city: { font: `600 ${p / 3.2}px "JetBrains Mono", monospace`, align: 'center', base: 'middle', fill: '#f8fafc', stroke: 'rgba(0,0,0,0.85)', width: 2 },
                cityPremium: { font: `600 ${p / 3.2}px "JetBrains Mono", monospace`, align: 'center', base: 'middle', fill: '#fde047', stroke: 'rgba(0,0,0,0.85)', width: 2 },
                defense: { font: `bold ${p / 4}px Arial`, align: 'right', base: 'top', fill: '#fff', stroke: 'rgba(0,0,0,0.85)', width: 2 },
                unit: { font: `bold ${p / 3.4}px Arial`, align: 'center', base: 'middle', fill: '#fff', stroke: '#000', width: 1.5 },
                warning: { font: `bold ${p / 3.4}px Arial`, align: 'center', base: 'middle', fill: '#fca5a5' },
                timerBuild: { font: `bold ${p / 4.5}px "JetBrains Mono", monospace`, align: 'center', base: 'middle', fill: '#ffffff', stroke: '#000', width: 1.2 },
                timerUnit: { font: `bold ${p / 4.5}px "JetBrains Mono", monospace`, align: 'center', base: 'middle', fill: '#7dd3fc', stroke: '#000', width: 1.2 }
            };
        }

        function getCityEntry(rawName) {
            let entry = cityNames.get(rawName);
            if (entry !== undefined) return entry;
            if (cityNames.size > 500) cityNames.clear();

            const clean = sanitizeAndDisplay(String(rawName));
            const nl = clean.indexOf('\n');
            const lines = nl === -1 ? [clean] : [clean.slice(0, nl), clean.slice(nl + 1)];

            ctx.font = textStyles.city.font;
            let maxW = 0;
            for (let i = 0; i < lines.length; i++) {
                const w = ctx.measureText(lines[i]).width;
                if (w > maxW) maxW = w;
            }
            entry = { lines, maxW };
            cityNames.set(rawName, entry);
            return entry;
        }

        function getOutlinedUnit(unitImg, armyColor) {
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

                const innerPad = Math.max(2, Math.round(Math.max(sw, sh) * CFG.OUTLINE_RATIO));
                const outerPad = Math.max(1, Math.round(Math.max(sw, sh) * CFG.OUTLINE_OUTER_RATIO));
                const totalPad = innerPad + outerPad;

                const inner = document.createElement('canvas');
                inner.width = sw + innerPad * 2;
                inner.height = sh + innerPad * 2;
                const ic = inner.getContext('2d');
                for (let i = 0; i < CFG.OUTLINE_STEPS; i++) {
                    const a = (i / CFG.OUTLINE_STEPS) * Math.PI * 2;
                    ic.drawImage(
                        small,
                        innerPad + Math.round(Math.cos(a) * innerPad),
                        innerPad + Math.round(Math.sin(a) * innerPad)
                    );
                }

                const outer = document.createElement('canvas');
                outer.width = sw + totalPad * 2;
                outer.height = sh + totalPad * 2;
                const oc = outer.getContext('2d');
                for (let i = 0; i < 8; i++) {
                    const a = (i / 8) * Math.PI * 2;
                    oc.drawImage(
                        inner,
                        outerPad + Math.round(Math.cos(a) * outerPad),
                        outerPad + Math.round(Math.sin(a) * outerPad)
                    );
                }

                const darkBase = document.createElement('canvas');
                darkBase.width = outer.width;
                darkBase.height = outer.height;
                const dc = darkBase.getContext('2d');
                dc.drawImage(outer, 0, 0);
                dc.globalCompositeOperation = 'source-in';
                dc.fillStyle = 'rgba(0, 0, 0, 0.85)';
                dc.fillRect(0, 0, darkBase.width, darkBase.height);

                cached = {
                    source: small,
                    inner: inner,
                    darkBase: darkBase,
                    outerPad: outerPad,
                    totalPad: totalPad,
                    sw: sw,
                    sh: sh,
                    colors: new Map()
                };
                outlineCache.set(unitImg, cached);
            }

            let rec = cached.colors.get(armyColor);
            if (!rec) {
                if (cached.colors.size > 64) cached.colors.clear();

                const cw = cached.darkBase.width;
                const ch = cached.darkBase.height;

                const tinted = document.createElement('canvas');
                tinted.width = cached.inner.width;
                tinted.height = cached.inner.height;
                const tc = tinted.getContext('2d');
                tc.drawImage(cached.inner, 0, 0);
                tc.globalCompositeOperation = 'source-in';
                tc.fillStyle = armyColor;
                tc.fillRect(0, 0, tinted.width, tinted.height);

                const canvas = document.createElement('canvas');
                canvas.width = cw;
                canvas.height = ch;
                const c = canvas.getContext('2d');

                c.fillStyle = 'rgba(0, 0, 0, 0.32)';
                c.beginPath();
                c.ellipse(
                    cw * 0.5,
                    ch - cached.totalPad - cached.sh * 0.08,
                    cached.sw * 0.36,
                    Math.max(1.5, cached.sh * 0.11),
                    0,
                    0,
                    Math.PI * 2
                );
                c.fill();

                c.drawImage(cached.darkBase, 0, 0);
                c.drawImage(tinted, cached.outerPad, cached.outerPad);
                c.drawImage(cached.source, cached.totalPad, cached.totalPad);

                rec = {
                    canvas: canvas,
                    offX: cached.totalPad / cached.sw,
                    offY: cached.totalPad / cached.sh
                };
                cached.colors.set(armyColor, rec);
            }
            return rec;
        }

        function clearBatches() {
            clearRects(bgBatch);
            zoneList.length = 0;
            clearRects(zoneBorderBatch);
            clearRects(invaderBatch);
            clearRects(invaderBuildBatch);
            clearRects(invaderBorderBatch);
            clearRects(borderBatch);
            clearRects(selFillBatch);
            clearRects(selBatch);
            clearRects(badgeBatch);

            images_.length = 0;
            buildConstructImgs.length = 0;
            unitImgs.length = 0;
            iconImgs.length = 0;
            defIcons.length = 0;
            unitLocks.length = 0;
            for (let i = 0; i < TEXT_NAMES.length; i++) texts[TEXT_NAMES[i]].length = 0;
            gridVisible = false;
        }

        function collectCell(cell, x, y, detailed) {
            const px = x * P;
            const py = y * P;
            const userColor = cell.user_color;
            const tileSize = P + tileOverlap;

            pushRect(bgBatch, userColor || CFG.NEUTRAL_COLOR, px, py, tileSize, tileSize);

            const row = grid[y];
            const left = row ? row[x - 1] : null;
            const right = row ? row[x + 1] : null;
            const up = grid[y - 1] ? grid[y - 1][x] : null;
            const down = grid[y + 1] ? grid[y + 1][x] : null;

            if (userColor) {
                const bw = borderWidth;
                if (!left || left.user_color !== userColor) pushRect(borderBatch, CFG.BORDER_COLOR, px, py, bw, P);
                if (!right || right.user_color !== userColor) pushRect(borderBatch, CFG.BORDER_COLOR, px + P - bw, py, bw, P);
                if (!up || up.user_color !== userColor) pushRect(borderBatch, CFG.BORDER_COLOR, px, py, P, bw);
                if (!down || down.user_color !== userColor) pushRect(borderBatch, CFG.BORDER_COLOR, px, py + P - bw, P, bw);
            }

            const buildType = cell.build_type;
            const buildTime = (detailed && buildType != null && typeof cell.build_timer === 'number')
                ? lockLabel(cell.build_timer)
                : '';

            let buildImg = null;
            if (buildType != null) {
                const level = cell.build_level || 1;
                if (states.build?.id_type) {
                    const key = buildType * 100 + level;
                    buildImg = buildImages.get(key);
                    if (buildImg === undefined) {
                        const name = getStateValue(states.build.id_type, buildType);
                        buildImg = name ? cellImageSource()[name + level] || null : null;
                        buildImages.set(key, buildImg);
                    }
                }
                if (buildImg) {
                    if (buildTime) {
                        buildConstructImgs.push(buildImg, px, py, P, P);
                    } else {
                        images_.push(buildImg, px, py, P, P);
                    }
                }

                if (cell.city_name) {
                    const entry = getCityEntry(cell.city_name);
                    const lineH = P * 0.34;
                    const padX = P * 0.14;
                    const padY = P * 0.06;
                    const boxW = entry.maxW + padX * 2;
                    const boxH = entry.lines.length * lineH + padY * 2;
                    const cx = px + P * 0.5;
                    const boxY = py - boxH - P * 0.08;

                    pushRect(badgeBatch, BADGE_COLORS.city, cx - boxW * 0.5, boxY, boxW, boxH);
                    const cityText = cell.user_premium ? texts.cityPremium : texts.city;
                    for (let i = 0; i < entry.lines.length; i++) {
                        cityText.push(entry.lines[i], cx, boxY + padY + lineH * (i + 0.5));
                    }
                }
            }

            const inv = cell.invader_color;
            if (inv && inv !== userColor) {
                pushRect(buildImg ? invaderBuildBatch : invaderBatch, inv, px, py, tileSize, tileSize);
                const ibw = borderWidth * 1.15;
                if (!left || left.invader_color !== inv) pushRect(invaderBorderBatch, inv, px, py, ibw, P);
                if (!right || right.invader_color !== inv) pushRect(invaderBorderBatch, inv, px + P - ibw, py, ibw, P);
                if (!up || up.invader_color !== inv) pushRect(invaderBorderBatch, inv, px, py, P, ibw);
                if (!down || down.invader_color !== inv) pushRect(invaderBorderBatch, inv, px, py + P - ibw, P, ibw);
            }

            const armyType = cell.army_type;
            const hasArmy = armyType != null && cell.army_count > 0;
            const unitTime = (detailed && hasArmy && typeof cell.unit_timer === 'number')
                ? lockLabel(cell.unit_timer)
                : '';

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
                        const rec = getOutlinedUnit(unitImg, armyColor);
                        const offX = rec.offX * P;
                        const offY = rec.offY * P;
                        unitImgs.push(rec.canvas, px - offX, py - offY, P + offX * 2, P + offY * 2);
                    } else {
                        unitImgs.push(unitImg, px, py, P, P);
                    }
                }

                if (detailed) {
                    const countStr = numStr(cell.army_count);
                    const pillH = P * 0.32;
                    const pillW = Math.min(P * 0.92, Math.max(P * 0.36, countStr.length * P * 0.19 + P * 0.16));
                    const pillY = py + P - pillH - P * 0.04;
                    pushRect(badgeBatch, BADGE_COLORS.unit, px + (P - pillW) * 0.5, pillY, pillW, pillH);
                    texts.unit.push(countStr, px + P * 0.5, pillY + pillH * 0.52);
                }
            }

            if (!detailed) return;

            const isOwn = cell.user_id == null || cell.user_id === -1 || cell.user_id === myId;
            if (buildType != null && isOwn) {
                let depleted = false;
                if (buildType === depleteIds.logger) depleted = cell.wood <= 0;
                else if (buildType === depleteIds.quarry) depleted = cell.stone <= 0;
                else if (buildType === depleteIds.metallurgical) depleted = cell.iron <= 0;
                else if (buildType === depleteIds.gold) depleted = cell.gold <= 0;

                if (depleted) {
                    const s = P * 0.34;
                    const wx = px + P * 0.05;
                    const wy = py + P * 0.05;
                    if (emojiIcons.error) {
                        iconImgs.push(emojiIcons.error, wx, wy, s, s);
                    } else {
                        pushRect(badgeBatch, BADGE_COLORS.warning, wx, wy, s, s);
                        texts.warning.push('!', wx + s * 0.5, wy + s * 0.52);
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
                    const s = P * 0.44;
                    defIcons.push(emojiIcons.shield, px + P - s - P * 0.02, py + P * 0.02, s, s);
                    texts.defense.push(numStr(defense), px + P - 2, py + 2);
                } else {
                    texts.defense.push('🛡️' + defense, px + P - 2, py + 2);
                }
            }

            if (buildTime && !hasArmy) {
                const bh = P * 0.3;
                const bw = Math.min(P * 0.92, Math.max(P * 0.44, buildTime.length * P * 0.14 + P * 0.14));
                const by = py + (P - bh) * 0.5;
                pushRect(badgeBatch, BADGE_COLORS.timerBuild, px + (P - bw) * 0.5, by, bw, bh);
                texts.timerBuild.push(buildTime, px + P * 0.5, by + bh * 0.52);
            }

            if (unitTime) {
                unitLocks.push(px, py);
                const uh = P * 0.28;
                const uw = Math.min(P * 0.92, Math.max(P * 0.44, unitTime.length * P * 0.14 + P * 0.14));
                const uy = py + P * 0.34;
                pushRect(badgeBatch, BADGE_COLORS.timerUnit, px + (P - uw) * 0.5, uy, uw, uh);
                texts.timerUnit.push(unitTime, px + P * 0.5, uy + uh * 0.52);
            }
        }

        function collectSelection(minX, minY, maxX, maxY) {
            if (!selection) return;
            const s = camera.scale;
            const frame = Math.max(1, 2 / s);

            const moves = selection.moves;
            if (moves && moves.length) {
                if (cachedMovesRef !== moves) {
                    moveSet.clear();
                    for (let i = 0, len = moves.length; i < len; i += 2) {
                        moveSet.add(moves[i] + ':' + moves[i + 1]);
                    }
                    cachedMovesRef = moves;
                }
                const width = Math.min(Math.max(1.8, 2.6 / s), P * 0.22);
                const outer = Math.min(width + frame, P * 0.3);
                for (let i = 0, len = moves.length; i < len; i += 2) {
                    const x = moves[i];
                    const y = moves[i + 1];
                    if (x < minX || x > maxX || y < minY || y > maxY) continue;
                    pushRect(selFillBatch, SEL_COLORS.moveFill, x * P, y * P, P, P);
                    addZonePerimeter(selBatch, SEL_COLORS.frame, moveSet, x, y, outer);
                    addZonePerimeter(selBatch, SEL_COLORS.moveBorder, moveSet, x, y, width);
                }
            }

            const attacks = selection.attacks;
            if (attacks && attacks.length) {
                const width = Math.min(Math.max(2, 3.2 / s), P * 0.25);
                const outer = Math.min(width + frame, P * 0.34);
                const attackSet = selection.attackSet;
                for (let i = 0, len = attacks.length; i < len; i += 2) {
                    const x = attacks[i];
                    const y = attacks[i + 1];
                    if (x < minX || x > maxX || y < minY || y > maxY) continue;
                    pushRect(selFillBatch, SEL_COLORS.attackFill, x * P, y * P, P, P);
                    addZonePerimeter(selBatch, SEL_COLORS.frame, attackSet, x, y, outer);
                    addZonePerimeter(selBatch, SEL_COLORS.attackBorder, attackSet, x, y, width);
                }
            }

            if (selection.x >= minX && selection.x <= maxX && selection.y >= minY && selection.y <= maxY) {
                const bw = Math.min(Math.max(2, 3.5 / s), P * 0.2);
                const len = P * 0.34;
                const px = selection.x * P;
                const py = selection.y * P;
                addCornerBrackets(selBatch, SEL_COLORS.frame, px - frame * 0.5, py - frame * 0.5, bw + frame, len + frame);
                addCornerBrackets(selBatch, SEL_COLORS.selected, px, py, bw, len);
            }
        }

        function flushBatches() {
            flushRects(bgBatch);
            drawGrid(gridMinX, gridMinY, gridMaxX, gridMaxY);
            flushCapitalZoneFills();
            flushRects(borderBatch);
            flushRects(selFillBatch);

            flushInvaderPatterns(invaderBatch, 1);

            drawImages(images_);
            if (buildConstructImgs.length) {
                ctx.globalAlpha = 0.55;
                drawImages(buildConstructImgs);
                ctx.globalAlpha = 1;
            }

            flushInvaderPatterns(invaderBuildBatch, 0.5);
            flushRects(invaderBorderBatch);

            drawImages(unitImgs);

            flushRects(zoneBorderBatch, 0.9);

            if (unitLocks.length) {
                ctx.fillStyle = 'rgba(14, 116, 144, 0.24)';
                for (let i = 0; i < unitLocks.length; i += 2) {
                    ctx.fillRect(unitLocks[i], unitLocks[i + 1], P, P);
                }
            }

            flushRects(selBatch);
            drawImages(iconImgs);
            drawImages(defIcons);
            flushRects(badgeBatch);

            const strokeScale = 1 / Math.max(0.6, Math.min(1.8, camera.scale));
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
                    ctx.lineWidth = st.width * strokeScale;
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

            collectCapitalZones(minX, minY, maxX, maxY);

            if (cellsPerPixel > CFG.COARSE_THRESHOLD) {
                const step = Math.max(1, Math.floor(cellsPerPixel * CFG.COARSE_STEP_FACTOR));
                const size = P * step + tileOverlap;
                const startX = Math.floor(minX / step) * step;
                const startY = Math.floor(minY / step) * step;
                for (let y = startY; y <= maxY; y += step) {
                    const row = grid[y];
                    if (!row) continue;
                    for (let x = startX; x <= maxX; x += step) {
                        const cell = row[x];
                        if (cell) {
                            pushRect(bgBatch, cell.invader_color || cell.user_color || CFG.NEUTRAL_COLOR, x * P, y * P, size, size);
                        }
                    }
                }
                return;
            }

            const detailed = cellsPerPixel <= CFG.DETAIL_THRESHOLD;
            let seenMinX = Infinity, seenMinY = Infinity;
            let seenMaxX = -Infinity, seenMaxY = -Infinity;

            for (let y = minY; y <= maxY; y++) {
                const row = grid[y];
                if (!row) continue;
                for (let x = minX; x <= maxX; x++) {
                    const cell = row[x];
                    if (!cell) continue;
                    if (x < seenMinX) seenMinX = x;
                    if (x > seenMaxX) seenMaxX = x;
                    if (y < seenMinY) seenMinY = y;
                    if (y > seenMaxY) seenMaxY = y;
                    collectCell(cell, x, y, detailed);
                }
            }

            if (detailed && seenMinX <= seenMaxX) {
                gridVisible = true;
                gridMinX = seenMinX;
                gridMinY = seenMinY;
                gridMaxX = seenMaxX;
                gridMaxY = seenMaxY;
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
            borderWidth = Math.max(0.8, 2.2 / camera.scale);
            tileOverlap = Math.min(0.6 / camera.scale, P * 0.1);
            const nextBucket = camera.scale <= 1 ? 1 : camera.scale <= 2 ? 2 : camera.scale <= 4 ? 4 : 8;
            if (nextBucket !== hatchZoomBucket) {
                hatchZoomBucket = nextBucket;
                invaderPatterns.clear();
            }
            if (stylesPixelSize !== P) buildTextStyles(P);

            if (capitalsNeedScan) capitalsNeedScan = !scanCapitals();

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
        let lastGrid = null;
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
                    invaderPatterns.clear();
                }
                lastGraphics = gameSettings.graphics;
                lastPixelSize = PIXEL_SIZE;
                renderCache.needsRedraw = true;
            }

            if (lastGrid !== gameSettings.grid) {
                lastGrid = gameSettings.grid;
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
            if (lastGrid === null) lastGrid = gameSettings.grid;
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

    function awaitGuestInfo() {
        return new Promise(function (resolve) {
            guestInfoResolve = resolve;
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

        const delay = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

        const retryAsync = async function (run, status) {
            for (;;) {
                try {
                    return await run();
                } catch (err) {
                    console.error(err);
                    updateStatus(status + ' · ' + i18n.t('game.loading_retry'));
                    await delay(3000);
                }
            }
        };

        updateStatus(i18n.t('game.loading_connection'));
        await awaitGuestInfo();

        updateStatus(i18n.t('game.loading_images'));
        await retryAsync(loadAllImages, i18n.t('game.loading_images'));
        emojiSprites = createEmojiSprites(PIXEL_SIZE);

        updateStatus(i18n.t('game.loading_particles'));
        Particles.init(PIXEL_SIZE);

        if (isGuest) {
            updateStatus(i18n.t('game.loading_game'));
            states = await retryAsync(async function () {
                const response = await sendAsyncMessage("default_states");
                if (!response || !response.data) throw new Error('default_states_empty');
                return response.data;
            }, i18n.t('game.loading_game'));

            updateStatus(i18n.t('game.loading_map'));
            window.addEventListener('resize', onWindowResize);
            resizeCanvas();

            camera.x = canvas.width / 2 - guestViewX * PIXEL_SIZE * camera.scale;
            camera.y = canvas.height / 2 - guestViewY * PIXEL_SIZE * camera.scale;
            sendCameraUpdate(true);

            await awaitInitialChunks();

            MapRenderer.renderFrame(Date.now());
            overlay.remove();
            showNotification(i18n.t('game.guest_welcome'));
            return;
        }

        updateStatus(i18n.t('game.loading_user'));
        userData = await retryAsync(async function () {
            const response = await sendAsyncMessage("user_get_data");
            if (!response || !response.data) throw new Error('user_get_data_empty');
            return response.data;
        }, i18n.t('game.loading_user'));
        setUserPremium(userData && userData.is_premium);
        console.log(userData);

        updateStatus(i18n.t('game.loading_chat'));
        await retryAsync(initChat, i18n.t('game.loading_chat'));

        updateStatus(i18n.t('game.loading_game'));
        states = await retryAsync(async function () {
            const response = await sendAsyncMessage("default_states");
            if (!response || !response.data) throw new Error('default_states_empty');
            return response.data;
        }, i18n.t('game.loading_game'));
        initAiStates(states.ai);
        console.log(states);
        updateStats(userData, states);

        let capitalX = userData ? userData.capital_X : undefined;
        let capitalY = userData ? userData.capital_Y : undefined;
        if (typeof capitalX !== 'number' || typeof capitalY !== 'number') {
            updateStatus(i18n.t('game.loading_spawn'));
            const spawnResponse = await retryAsync(async function () {
                const response = await sendAsyncMessage("user_spawn", { language: i18n.lang });
                if (!response || !response.data ||
                    typeof response.data.x !== 'number' || typeof response.data.y !== 'number') {
                    throw new Error('user_spawn_invalid');
                }
                return response;
            }, i18n.t('game.loading_spawn'));
            capitalX = spawnResponse.data.x;
            capitalY = spawnResponse.data.y;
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

    if (!isGuest) {
        refreshBadge();

        initTutorial({
            getUser: function () { return userData; },
            openMail: openMail
        });
    }

    MapRenderer.start();

    if (!isGuest && !(userData && userData.is_premium)) openPremiumAd();
});