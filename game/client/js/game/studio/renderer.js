// client/js/game/studio/renderer.js
import { images } from '/js/game/images.js';
import { getStateValue } from '/js/game/prices.js';
import { buildState, movingArmies, cellKey } from '/js/game/studio/scene.js';

const TILE_PIXELS = 15;
const NEUTRAL_COLOR = '#555555';
const DEFAULT_BACKGROUND = '#0a0a0a';
const BORDER_COLOR = 'rgba(0, 0, 0, 0.42)';
const GRID_COLOR = 'rgba(255, 255, 255, 0.07)';
const BADGE_COLOR = 'rgba(15, 23, 42, 0.72)';
const CITY_BADGE_COLOR = 'rgba(15, 23, 42, 0.78)';
const EFFECT_COLORS = {
    attack: '#fca5a5',
    explosion: '#f97316',
    nuke: '#fde047',
    spark: '#7dd3fc'
};

export const createRenderer = (canvas) => {
    const ctx = canvas.getContext('2d');
    let states = null;

    const setStates = (value) => {
        states = value;
    };

    const buildImage = (cell) => {
        if (cell.build_type == null || !states || !states.build) return null;
        const name = getStateValue(states.build.id_type, cell.build_type);
        if (!name) return null;
        return images[name + (cell.build_level || 1)] || null;
    };

    const unitImage = (cell) => {
        if (cell.army_type == null || !states || !states.unit) return null;
        const name = getStateValue(states.unit.id_type, cell.army_type);
        if (!name) return null;
        return images[name + '.png'] || null;
    };

    const ownerAt = (cells, x, y) => {
        const cell = cells.get(cellKey(x, y));
        return cell ? cell.user_color : null;
    };

    const invaderAt = (cells, x, y) => {
        const cell = cells.get(cellKey(x, y));
        return cell ? cell.invader_color : null;
    };

    const drawGrid = (camera, width, height, tile) => {
        if (tile < 16) return;

        const halfW = width / 2 / tile;
        const halfH = height / 2 / tile;
        const minX = Math.max(0, Math.floor(camera.x - halfW));
        const maxX = Math.min(2048, Math.ceil(camera.x + halfW));
        const minY = Math.max(0, Math.floor(camera.y - halfH));
        const maxY = Math.min(2048, Math.ceil(camera.y + halfH));

        ctx.strokeStyle = GRID_COLOR;
        ctx.lineWidth = 1 / tile;
        ctx.beginPath();

        for (let x = minX; x <= maxX; x++) {
            ctx.moveTo(x, minY);
            ctx.lineTo(x, maxY);
        }

        for (let y = minY; y <= maxY; y++) {
            ctx.moveTo(minX, y);
            ctx.lineTo(maxX, y);
        }

        ctx.stroke();
    };

    const drawCellBase = (cells, cell) => {
        const x = cell.x;
        const y = cell.y;
        const color = cell.user_color || NEUTRAL_COLOR;

        ctx.fillStyle = color;
        ctx.fillRect(x, y, 1.02, 1.02);

        const left = ownerAt(cells, x - 1, y);
        const right = ownerAt(cells, x + 1, y);
        const up = ownerAt(cells, x, y - 1);
        const down = ownerAt(cells, x, y + 1);
        const width = 0.055;

        ctx.fillStyle = BORDER_COLOR;

        if (left !== color) ctx.fillRect(x, y, width, 1);
        if (right !== color) ctx.fillRect(x + 1 - width, y, width, 1);
        if (up !== color) ctx.fillRect(x, y, 1, width);
        if (down !== color) ctx.fillRect(x, y + 1 - width, 1, width);
    };

    const drawInvader = (cells, cell) => {
        const invader = cell.invader_color;
        if (!invader || invader === cell.user_color) return;

        const x = cell.x;
        const y = cell.y;

        ctx.save();
        ctx.beginPath();
        ctx.rect(x, y, 1, 1);
        ctx.clip();
        ctx.globalAlpha = 0.35;
        ctx.fillStyle = invader;
        ctx.fillRect(x, y, 1, 1);
        ctx.globalAlpha = 0.5;
        ctx.strokeStyle = invader;
        ctx.lineWidth = 0.06;
        ctx.beginPath();

        for (let offset = -1; offset < 1; offset += 0.25) {
            ctx.moveTo(x + offset, y);
            ctx.lineTo(x + offset + 1, y + 1);
        }

        ctx.stroke();
        ctx.restore();

        const invLeft = invaderAt(cells, x - 1, y);
        const invRight = invaderAt(cells, x + 1, y);
        const invUp = invaderAt(cells, x, y - 1);
        const invDown = invaderAt(cells, x, y + 1);
        const width = 0.09;

        ctx.fillStyle = invader;

        if (invLeft !== invader) ctx.fillRect(x, y, width, 1);
        if (invRight !== invader) ctx.fillRect(x + 1 - width, y, width, 1);
        if (invUp !== invader) ctx.fillRect(x, y, 1, width);
        if (invDown !== invader) ctx.fillRect(x, y + 1 - width, 1, width);
    };

    const drawBuilding = (cell) => {
        const image = buildImage(cell);
        if (!image) return;
        ctx.drawImage(image, cell.x, cell.y, 1, 1);
    };

    const view = { width: 0, height: 0, tile: 0, camera: { x: 0, y: 0, zoom: 1 } };
    const badges = [];

    const screenX = (worldX) => view.width / 2 + (worldX - view.camera.x) * view.tile;
    const screenY = (worldY) => view.height / 2 + (worldY - view.camera.y) * view.tile;

    const drawCityLabel = (cell) => {
        if (!cell.city_name || view.tile < 10) return;

        const tile = view.tile;
        const lines = String(cell.city_name).split('\n');
        const fontPx = Math.max(7, Math.round(tile / 3.2));
        const padX = Math.round(tile * 0.14);
        const padY = Math.round(tile * 0.06);
        const lineH = Math.round(tile * 0.34);

        ctx.font = '600 ' + fontPx + 'px "JetBrains Mono", monospace';
        ctx.textAlign = 'center';
        ctx.textBaseline = 'middle';

        let maxW = 0;
        for (let i = 0; i < lines.length; i++) {
            const lineW = ctx.measureText(lines[i]).width;
            if (lineW > maxW) maxW = lineW;
        }

        const boxW = Math.ceil(maxW) + padX * 2;
        const boxH = lines.length * lineH + padY * 2;
        const cx = screenX(cell.x + 0.5);
        const boxY = screenY(cell.y) - boxH - Math.round(tile * 0.08);

        ctx.fillStyle = CITY_BADGE_COLOR;
        ctx.fillRect(cx - boxW / 2, boxY, boxW, boxH);

        ctx.lineWidth = Math.max(2, Math.round(fontPx * 0.16));
        ctx.strokeStyle = 'rgba(0, 0, 0, 0.85)';
        ctx.fillStyle = cell.user_premium ? '#fde047' : '#f8fafc';

        for (let i = 0; i < lines.length; i++) {
            const y = boxY + padY + lineH * (i + 0.5);
            ctx.strokeText(lines[i], cx, y);
            ctx.fillText(lines[i], cx, y);
        }
    };

    const drawUnitBadge = (label, worldX, worldY) => {
        const tile = view.tile;
        if (tile < 10) return;

        const maxW = tile * 0.92;
        let fontPx = Math.max(7, Math.round(tile / 3.4));
        const padX = Math.max(2, Math.round(fontPx * 0.4));

        ctx.font = 'bold ' + fontPx + 'px Arial, sans-serif';
        ctx.textAlign = 'center';
        ctx.textBaseline = 'middle';

        let textW = ctx.measureText(label).width;

        if (textW + padX * 2 > maxW) {
            fontPx = Math.max(6, Math.floor(fontPx * (maxW - padX * 2) / textW));
            ctx.font = 'bold ' + fontPx + 'px Arial, sans-serif';
            textW = ctx.measureText(label).width;

            if (textW + padX * 2 > maxW) return;
        }

        const pillW = Math.max(tile * 0.36, Math.min(maxW, Math.ceil(textW) + padX * 2));
        const pillH = Math.max(fontPx + 4, Math.round(tile * 0.32));
        const cx = screenX(worldX);
        const top = screenY(worldY + 1) - pillH - Math.round(tile * 0.04);
        const ty = top + pillH * 0.52;

        ctx.fillStyle = BADGE_COLOR;
        ctx.fillRect(cx - pillW / 2, top, pillW, pillH);

        ctx.lineWidth = Math.max(1, Math.round(fontPx * 0.1));
        ctx.strokeStyle = 'rgba(0, 0, 0, 0.85)';
        ctx.fillStyle = '#ffffff';
        ctx.strokeText(label, cx, ty);
        ctx.fillText(label, cx, ty);
    };

    const drawUnitDot = (cx, cy, color) => {
        ctx.fillStyle = color || NEUTRAL_COLOR;
        ctx.beginPath();
        ctx.arc(cx, cy, 0.32, 0, Math.PI * 2);
        ctx.fill();
        ctx.lineWidth = 0.07;
        ctx.strokeStyle = 'rgba(0, 0, 0, 0.6)';
        ctx.stroke();
    };

    const drawUnit = (cell) => {
        if (cell.army_type == null || !(cell.army_count > 0)) return;

        const image = unitImage(cell);

        if (image) {
            ctx.drawImage(image, cell.x, cell.y, 1, 1);
        } else {
            drawUnitDot(cell.x + 0.5, cell.y + 0.5, cell.army_color);
        }

        badges[badges.length] = String(cell.army_count);
        badges[badges.length] = cell.x + 0.5;
        badges[badges.length] = cell.y;
    };

    const drawMovingArmy = (moving, time) => {
        const progress = Math.min(1, Math.max(0, (time - moving.at) / moving.ms));
        const cx = moving.from_x + (moving.to_x - moving.from_x) * progress;
        const cy = moving.from_y + (moving.to_y - moving.from_y) * progress;

        const cell = {
            army_type: moving.army_type,
            army_color: moving.army_color
        };
        const image = unitImage(cell);

        if (image) {
            ctx.drawImage(image, cx, cy, 1, 1);
        } else {
            drawUnitDot(cx + 0.5, cy + 0.5, moving.army_color);
        }

        badges[badges.length] = String(moving.army_count);
        badges[badges.length] = cx + 0.5;
        badges[badges.length] = cy;
    };

    const drawAttack = (step, time) => {
        const progress = Math.min(1, Math.max(0, (time - step.at) / step.ms));
        const sx = step.from_x + 0.5;
        const sy = step.from_y + 0.5;
        const tx = step.to_x + 0.5;
        const ty = step.to_y + 0.5;

        if (progress < 0.6) {
            const t = progress / 0.6;
            ctx.strokeStyle = EFFECT_COLORS.attack;
            ctx.lineWidth = 0.14;
            ctx.beginPath();
            ctx.moveTo(sx, sy);
            ctx.lineTo(sx + (tx - sx) * t, sy + (ty - sy) * t);
            ctx.stroke();
        }

        if (progress >= 0.5) {
            const k = (progress - 0.5) / 0.5;
            ctx.globalAlpha = 1 - k;
            ctx.fillStyle = step.explosion ? EFFECT_COLORS.explosion : EFFECT_COLORS.attack;
            ctx.beginPath();
            ctx.arc(tx, ty, 0.2 + k * 0.75, 0, Math.PI * 2);
            ctx.fill();
            ctx.globalAlpha = 1;
        }
    };

    const drawEffect = (step, time) => {
        const progress = Math.min(1, Math.max(0, (time - step.at) / step.ms));
        const radius = step.effect === 'nuke' ? 0.3 + progress * 2.4 : 0.25 + progress * 1.1;

        ctx.globalAlpha = 1 - progress;
        ctx.fillStyle = step.color || EFFECT_COLORS[step.effect] || EFFECT_COLORS.attack;
        ctx.beginPath();
        ctx.arc(step.x + 0.5, step.y + 0.5, radius, 0, Math.PI * 2);
        ctx.fill();
        ctx.globalAlpha = 1;
    };

    const drawTitles = (active, time, width, height) => {
        for (let i = 0; i < active.length; i++) {
            const step = active[i];
            if (step.kind !== 'text') continue;

            const progress = Math.min(1, Math.max(0, (time - step.at) / step.ms));
            let alpha = 1;

            if (progress < 0.08) alpha = progress / 0.08;
            else if (progress > 0.92) alpha = (1 - progress) / 0.08;

            const fontSize = Math.round(height * 0.05);
            const y = step.pos === 'top' ? height * 0.12 : (step.pos === 'center' ? height * 0.5 : height * 0.86);

            ctx.globalAlpha = Math.max(0, Math.min(1, alpha));
            ctx.font = '700 ' + fontSize + 'px "JetBrains Mono", monospace';
            ctx.textAlign = 'center';
            ctx.textBaseline = 'middle';
            ctx.lineWidth = Math.max(2, fontSize * 0.1);
            ctx.strokeStyle = 'rgba(0, 0, 0, 0.85)';
            ctx.strokeText(step.text, width / 2, y);
            ctx.fillStyle = '#f8fafc';
            ctx.fillText(step.text, width / 2, y);
            ctx.globalAlpha = 1;
        }
    };

    const render = (steps, time) => {
        const width = canvas.width;
        const height = canvas.height;
        const state = buildState(steps, time);
        const camera = state.camera;
        const tile = TILE_PIXELS * camera.zoom;

        view.width = width;
        view.height = height;
        view.tile = tile;
        view.camera = camera;
        badges.length = 0;

        ctx.setTransform(1, 0, 0, 1, 0, 0);
        ctx.fillStyle = state.scene.background || DEFAULT_BACKGROUND;
        ctx.fillRect(0, 0, width, height);

        ctx.save();
        ctx.translate(width / 2, height / 2);
        ctx.scale(tile, tile);
        ctx.translate(-camera.x, -camera.y);

        drawGrid(camera, width, height, tile);

        state.scene.cells.forEach((cell) => {
            drawCellBase(state.scene.cells, cell);
        });

        state.scene.cells.forEach((cell) => {
            drawInvader(state.scene.cells, cell);
        });

        state.scene.cells.forEach((cell) => {
            drawBuilding(cell);
        });

        const moving = movingArmies(state.active);
        const hidden = new Set();

        for (let i = 0; i < moving.length; i++) {
            hidden.add(cellKey(moving[i].to_x, moving[i].to_y));
        }

        state.scene.cells.forEach((cell) => {
            if (hidden.has(cellKey(cell.x, cell.y))) return;
            drawUnit(cell);
        });

        for (let i = 0; i < moving.length; i++) {
            drawMovingArmy(moving[i], time);
        }

        for (let i = 0; i < state.active.length; i++) {
            const step = state.active[i];
            if (step.kind === 'unit_attack') drawAttack(step, time);
            else if (step.kind === 'effect') drawEffect(step, time);
        }

        ctx.restore();

        state.scene.cells.forEach((cell) => {
            drawCityLabel(cell);
        });

        for (let i = 0; i < badges.length; i += 3) {
            drawUnitBadge(badges[i], badges[i + 1], badges[i + 2]);
        }

        drawTitles(state.active, time, width, height);
    };

    return { render, setStates };
};