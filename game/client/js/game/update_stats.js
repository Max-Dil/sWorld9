// client/js/game/update_stats.js
import { ENERGY_LIMIT } from '/js/game/config.js';
import { serverNowMs } from '/js/game/server_time.js';

const LIMIT_FIELDS = {
    money: 'limit_money',
    wood: 'limit_resources',
    stone: 'limit_resources',
    iron: 'limit_resources',
    gold: 'limit_resources',
    military: 'limit_military',
    count_squads: 'limit_squads'
};

const COUNT_IDS = {
    'stat-unit': 'count_unit',
    'stat-tank': 'count_tank',
    'stat-artillery': 'count_artillery',
    'stat-nuclear_artillery': 'count_nuclear_artillery',
    'stat-cells': 'count_cells'
};

const simpleStats = new Map();
const bars = new Map();
let barNames = null;

function getSimple(id) {
    let el = simpleStats.get(id);
    if (el === undefined) {
        el = document.getElementById(id);
        if (el) simpleStats.set(id, el);
    }
    return el;
}

function getBar(name) {
    let bar = bars.get(name);
    if (bar === undefined) {
        bar = {
            val: document.getElementById(`stat-${name}-val`),
            fill: document.getElementById(`stat-${name}-fill`)
        };
        bars.set(name, bar);
    }
    return bar;
}

function getStateValues(collection) {
    if (collection instanceof Map) return Array.from(collection.values());
    return collection ? Object.values(collection) : [];
}

function getBarNames(states) {
    if (barNames) return barNames;
    const names = getStateValues(states.resource?.id_type);
    names.push('energy', 'military', 'count_squads');
    barNames = names;
    return barNames;
}

function formatNumber(num) {
    if (num == null) return '—';
    if (num >= 1_000_000) {
        return (num / 1_000_000).toFixed(1) + 'M';
    }
    if (num >= 1_000) {
        return (num / 1_000).toFixed(1) + 'K';
    }
    return Math.floor(num).toString();
}

function setText(el, text) {
    if (el) el.textContent = text;
}

let moveDeadline = 0;
let moveDuration = 0;
let moveTimerId = null;
let moveTimerEl = null;

function padTwo(value) {
    return value < 10 ? '0' + value : String(value);
}

function updateMoveTimer() {
    if (!moveTimerEl) moveTimerEl = document.getElementById('stat-move');
    if (!moveTimerEl || moveDuration <= 0) return;
    let remain = Math.ceil((moveDeadline - serverNowMs()) / 1000);
    while (remain <= 0) {
        moveDeadline += moveDuration;
        remain = Math.ceil((moveDeadline - serverNowMs()) / 1000);
    }
    const h = Math.floor(remain / 3600);
    const m = Math.floor((remain % 3600) / 60);
    const s = remain % 60;
    moveTimerEl.textContent = padTwo(h) + ':' + padTwo(m) + ':' + padTwo(s);
}

let shieldUntil = 0;
let shieldIntervalId = null;
let shieldRowEl = null;
let shieldEl = null;

function updateShieldTimer() {
    if (!shieldRowEl || !shieldEl) {
        shieldRowEl = document.getElementById('stat-shield-row');
        shieldEl = document.getElementById('stat-shield');
        if (!shieldRowEl || !shieldEl) return;
    }
    const remain = Math.floor((shieldUntil * 1000 - serverNowMs()) / 1000);
    if (remain <= 0) {
        shieldRowEl.hidden = true;
        return;
    }
    shieldRowEl.hidden = false;
    const h = Math.floor(remain / 3600);
    const m = Math.floor((remain % 3600) / 60);
    const s = remain % 60;
    shieldEl.textContent = padTwo(h) + ':' + padTwo(m) + ':' + padTwo(s);
}

function updateBar(name, data) {
    const bar = getBar(name);
    if (!bar.val && !bar.fill) return;

    const max = name === 'energy' ? ENERGY_LIMIT : (data[LIMIT_FIELDS[name]] || 0);
    const current = data[name] || 0;

    let pct = 0;
    if (max > 0) {
        pct = Math.min((current / max) * 100, 100);
        setText(bar.val, `${formatNumber(current)}/${formatNumber(max)}`);
    } else if (current > 0) {
        setText(bar.val, formatNumber(current));
    } else {
        setText(bar.val, `${formatNumber(current)}/${formatNumber(max)}`);
    }

    if (bar.fill) {
        bar.fill.style.width = `${pct}%`;
        bar.fill.classList.remove('warn', 'full');
        if (max > 0 && pct >= 100) {
            bar.fill.classList.add('full');
        } else if (max > 0 && pct >= 90) {
            bar.fill.classList.add('warn');
        }
    }
}

function updateCounts(data) {
    for (const id in COUNT_IDS) {
        setText(getSimple(id), formatNumber(data[COUNT_IDS[id]] ?? 0));
    }
}

export function updateStats(data, states) {
    if (!data || !states) return;

    setText(getSimple('stat-cell-price'), data.creation_cost != null ? Number(data.creation_cost).toFixed(2) : '—');
    setText(getSimple('stat-id'), data.id ?? '—');

    const names = getBarNames(states);
    for (let i = 0; i < names.length; i++) {
        updateBar(names[i], data);
    }

    updateCounts(data);
    updateMoveTimer();
    shieldUntil = typeof data.protect_until === 'number' && data.protect_until > 0 ? data.protect_until : 0;
    updateShieldTimer();
    if (shieldIntervalId === null) shieldIntervalId = setInterval(updateShieldTimer, 1000);
}

export function resetStats(states) {
    setText(getSimple('stat-cell-price'), '—');
    setText(getSimple('stat-id'), '—');

    shieldUntil = 0;
    if (shieldRowEl) shieldRowEl.hidden = true;

    for (const id in COUNT_IDS) {
        setText(getSimple(id), '—');
    }

    if (!states) return;

    const names = getBarNames(states);
    for (let i = 0; i < names.length; i++) {
        const bar = getBar(names[i]);
        setText(bar.val, '—/—');
        if (bar.fill) {
            bar.fill.style.width = '0%';
            bar.fill.classList.remove('warn', 'full');
        }
    }
}

export function setMoveTimer(lastMove, duration) {
    if (typeof lastMove !== 'number' || lastMove <= 0 || typeof duration !== 'number' || duration <= 0) return;
    moveDuration = duration * 1000;
    moveDeadline = (lastMove + duration) * 1000;
    updateMoveTimer();
    if (moveTimerId === null) {
        moveTimerId = setInterval(updateMoveTimer, 5000);
    }
}