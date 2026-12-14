// client/js/game/studio/scene.js
const NEUTRAL_COLOR = '#555555';
const DEFAULT_BACKGROUND = '#0a0a0a';
const PALETTE = ['#e05252', '#e08a3c', '#e0c23c', '#7fbf4d', '#3cc4a0', '#3c9be0',
    '#5b6ce0', '#a25be0', '#e05bb4', '#c05b7a', '#8a9bb0', '#d9dde3'];

const WORLD_SIZE = 2048;

export const cellKey = (x, y) => x + ':' + y;

export const createScene = (background) => ({
    cells: new Map(),
    background: background || DEFAULT_BACKGROUND
});

export const colorFor = (user_id) => {
    if (typeof user_id !== 'number' || user_id === -1) return NEUTRAL_COLOR;
    return PALETTE[Math.abs(user_id) % PALETTE.length];
};

const copyCell = (cell) => ({
    x: cell.x,
    y: cell.y,
    user_id: cell.user_id,
    invader_id: cell.invader_id,
    army_id: cell.army_id,
    army_type: cell.army_type,
    army_count: cell.army_count,
    build_type: cell.build_type,
    build_level: cell.build_level,
    city_name: cell.city_name,
    user_premium: cell.user_premium,
    user_color: cell.user_color,
    invader_color: cell.invader_color,
    army_color: cell.army_color,
    wood: cell.wood,
    stone: cell.stone,
    iron: cell.iron,
    gold: cell.gold,
    build_timer_ms: cell.build_timer_ms
});

const putCell = (scene, cell, fallbackX, fallbackY) => {
    if (!cell) return;

    const x = typeof cell.x === 'number' ? cell.x : fallbackX;
    const y = typeof cell.y === 'number' ? cell.y : fallbackY;

    if (typeof x !== 'number' || typeof y !== 'number') return;

    const copy = copyCell(cell);
    copy.x = x;
    copy.y = y;
    scene.cells.set(cellKey(x, y), copy);
};

const CELL_STEP_KINDS = {
    cell_create: true,
    cell_owner: true,
    cell_capture: true,
    cell_resource: true,
    cell_city: true,
    build_create: true,
    build_ready: true,
    build_upgrade: true,
    build_remove: true,
    unit_create: true,
    unit_remove: true
};

const ANIMATED_KINDS = {
    unit_move: true,
    camera_pan: true,
    unit_attack: true,
    effect: true,
    text: true
};

export const isAnimated = (step) => ANIMATED_KINDS[step.kind] === true;

const applyCamera = (camera, step, time) => {
    if (step.kind === 'camera') {
        camera.x = step.x;
        camera.y = step.y;
        camera.zoom = step.zoom;
        return;
    }

    if (step.kind === 'camera_pan') {
        const end = step.at + step.ms;
        const t = end <= step.at ? 1 : Math.min(1, Math.max(0, (time - step.at) / step.ms));
        camera.x = step.from_x + (step.to_x - step.from_x) * t;
        camera.y = step.from_y + (step.to_y - step.from_y) * t;
        camera.zoom = step.from_zoom + (step.to_zoom - step.from_zoom) * t;
    }
};

export const buildState = (steps, time) => {
    const scene = createScene();
    const camera = { x: WORLD_SIZE / 2, y: WORLD_SIZE / 2, zoom: 3 };
    const active = [];

    for (let i = 0; i < steps.length; i++) {
        const step = steps[i];

        if (step.at > time) break;

        if (CELL_STEP_KINDS[step.kind] === true) {
            putCell(scene, step.cell, step.x, step.y);
        } else if (step.kind === 'cell_remove') {
            scene.cells.delete(cellKey(step.x, step.y));
        } else if (step.kind === 'clear') {
            scene.cells.clear();
        } else if (step.kind === 'background') {
            scene.background = step.color;
        } else if (step.kind === 'unit_move') {
            putCell(scene, step.source, step.from_x, step.from_y);
            putCell(scene, step.target, step.to_x, step.to_y);
        } else if (step.kind === 'unit_split') {
            putCell(scene, step.cell, step.from_x, step.from_y);
            putCell(scene, step.target, step.to_x, step.to_y);
        }

        if (step.kind === 'camera' || step.kind === 'camera_pan') {
            applyCamera(camera, step, time);
        }

        if (ANIMATED_KINDS[step.kind] === true && step.ms > 0 && time < step.at + step.ms) {
            active.push(step);
        }
    }

    return { scene, camera, active };
};

export const movingArmies = (active) => {
    const moving = [];

    for (let i = 0; i < active.length; i++) {
        const step = active[i];
        if (step.kind !== 'unit_move') continue;
        moving.push({
            from_x: step.from_x,
            from_y: step.from_y,
            to_x: step.to_x,
            to_y: step.to_y,
            at: step.at,
            ms: step.ms,
            army_id: step.target.army_id,
            army_type: step.target.army_type,
            army_count: step.target.army_count,
            army_color: step.target.army_color
        });
    }

    return moving;
};