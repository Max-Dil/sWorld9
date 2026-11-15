// client/js/game/prices.js
const REFUND_PERCENT = 0.1;

export function getStateValue(collection, key) {
    if (collection instanceof Map) return collection.get(key);
    if (Array.isArray(collection)) {
        const index = Number(key);
        return Number.isInteger(index) && index >= 1 ? collection[index - 1] : undefined;
    }
    return collection ? collection[key] : undefined;
}

function round2(value) {
    return Math.round(value * 100) / 100;
}

function entriesOf(table) {
    return table instanceof Map ? table.entries() : Object.entries(table);
}

function resourceMap(states, table, multiplier, floor) {
    const result = {};
    for (const entry of entriesOf(table)) {
        const name = getStateValue(states?.resource?.id_type, entry[0]);
        const base = Number(entry[1]) || 0;
        const amount = floor ? Math.floor(base * multiplier) : Math.ceil(base * multiplier);
        if (name && amount > 0) result[name] = amount;
    }
    return result;
}

function buildPrice(states, userData, buildType, level) {
    const levelPrice = getStateValue(getStateValue(states?.build?.price, buildType), level);
    if (!levelPrice) return null;
    const buildName = getStateValue(states?.build?.id_type, buildType);
    const growth = getStateValue(states?.build?.growth, buildType) ?? 0;
    const count = buildName != null ? userData?.['count_build_' + buildName] ?? 0 : 0;
    const multiplier = 1 + count * growth / 100;
    return resourceMap(states, levelPrice, multiplier, false);
}

function unitPrice(states, userData, unitType, count) {
    count = Math.trunc(Number(count));
    if (!Number.isFinite(count) || count < 1) return null;
    const basePrice = getStateValue(states?.unit?.price, unitType);
    if (!basePrice) return null;
    const unitName = getStateValue(states?.unit?.id_type, unitType);
    const growth = getStateValue(states?.unit?.growth, unitType) ?? 0;
    const owned = unitName != null ? userData?.['count_' + unitName] ?? 0 : 0;
    let multiplier = count;
    if (growth > 0) {
        const sum = count * owned + count * (count - 1) / 2;
        multiplier = count + sum * growth / 100;
    }
    return resourceMap(states, basePrice, multiplier, false);
}

function refundPrice(states, buildType, level) {
    const levelPrice = getStateValue(getStateValue(states?.build?.price, buildType), level);
    if (!levelPrice) return null;
    return resourceMap(states, levelPrice, REFUND_PERCENT, true);
}

function cellPrice(states, userData, grid, x, y) {
    const current = Number(userData?.creation_cost);
    const countCells = Number(userData?.count_cells);
    if (!Number.isFinite(current) || current < 1) return null;
    if (!Number.isFinite(countCells) || countCells < 0) return null;
    x = Math.trunc(Number(x));
    y = Math.trunc(Number(y));
    if (!Number.isFinite(x) || !Number.isFinite(y)) return null;
    const ownerId = userData?.id;
    let adjacent = 0;
    if (grid) {
        if (grid[y]?.[x - 1]?.user_id === ownerId) adjacent++;
        if (grid[y]?.[x + 1]?.user_id === ownerId) adjacent++;
        if (grid[y - 1]?.[x]?.user_id === ownerId) adjacent++;
        if (grid[y + 1]?.[x]?.user_id === ownerId) adjacent++;
    }
    let multiplier = 2 + 0.25 * countCells / 100;
    if (adjacent > 1) multiplier -= 0.2 * (adjacent - 1);
    return {
        current: round2(current),
        next: round2(current * multiplier),
        adjacent: adjacent
    };
}

export function getPrice(states, userData, grid, query) {
    if (!query || typeof query !== 'object') return null;
    switch (query.kind) {
        case 'build': return buildPrice(states, userData, query.build_type, query.level);
        case 'unit': return unitPrice(states, userData, query.unit_type, query.count);
        case 'cell': return cellPrice(states, userData, grid, query.x, query.y);
        case 'refund': return refundPrice(states, query.build_type, query.level);
        default: return null;
    }
}