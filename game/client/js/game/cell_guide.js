// client/js/game/cell_guide.js
import { getStateValue } from '/js/game/prices.js';

const RESOURCE_ORDER = ['money', 'wood', 'stone', 'iron', 'gold'];
const SVG_NS = 'http://www.w3.org/2000/svg';

function text(key, params) {
    return window.i18n ? window.i18n.t(key, params) : key;
}

function element(tag, className, content) {
    const el = document.createElement(tag);
    if (className) el.className = className;
    if (content !== undefined) el.textContent = content;
    return el;
}

function svgElement(tag, attrs) {
    const el = document.createElementNS(SVG_NS, tag);
    for (const key in attrs) el.setAttribute(key, attrs[key]);
    return el;
}

function chevron() {
    const svg = svgElement('svg', { viewBox: '0 0 16 16', 'aria-hidden': 'true' });
    svg.classList.add('ci-acc-chev');
    svg.appendChild(svgElement('path', {
        d: 'M6 4l5 4-5 4',
        fill: 'none',
        stroke: '#b0b0b0',
        'stroke-width': '2',
        'stroke-linecap': 'round',
        'stroke-linejoin': 'round'
    }));
    return svg;
}

function entryCount(table) {
    if (table instanceof Map) return table.size;
    if (Array.isArray(table)) return table.length;
    return table ? Object.keys(table).length : 0;
}

function sortedEntries(table) {
    const rows = table instanceof Map ? Array.from(table.entries()) : table ? Object.entries(table) : [];
    rows.sort((a, b) => (Number(a[0]) || 0) - (Number(b[0]) || 0));
    return rows;
}

function levelOf(list, level) {
    if (!list) return undefined;
    if (Array.isArray(list)) return list[level - 1];
    return getStateValue(list, level);
}

function fmtNum(value) {
    const num = Number(value);
    return Number.isInteger(num) ? String(num) : String(Math.round(num * 100) / 100);
}

function genResource(name) {
    return text('cell.gen_' + name);
}

function resourceEntries(states, table) {
    const rows = table instanceof Map ? Array.from(table.entries()) : table ? Object.entries(table) : [];
    const entries = [];
    for (let i = 0; i < rows.length; i++) {
        const name = getStateValue(states?.resource?.id_type, rows[i][0]);
        const amount = Number(rows[i][1]) || 0;
        if (!name || amount <= 0) continue;
        entries.push({ name: name, amount: amount });
    }
    entries.sort((a, b) => RESOURCE_ORDER.indexOf(a.name) - RESOURCE_ORDER.indexOf(b.name));
    return entries;
}

function composeResources(entries) {
    const parts = [];
    for (let i = 0; i < entries.length; i++) {
        parts.push(fmtNum(entries[i].amount) + ' ' + genResource(entries[i].name));
    }
    return parts.join(', ');
}

function guideRow(label, value) {
    const row = element('div', 'ci-row');
    row.append(
        element('span', 'ci-row-label', label),
        element('span', 'ci-row-value', value)
    );
    return row;
}

function guideNote(content, cls) {
    return element('div', 'ci-note' + (cls ? ' ' + cls : ''), content);
}

function guideIcon(images, key) {
    const box = element('div', 'ci-acc-icon');
    const img = images ? images[key] : null;
    if (img) {
        const el = document.createElement('img');
        el.src = img.src;
        el.alt = '';
        el.draggable = false;
        box.appendChild(el);
    } else {
        box.appendChild(element('div', 'ci-build-noimg', '?'));
    }
    return box;
}

function accordion(headChildren, open) {
    const item = element('div', 'ci-acc' + (open ? ' open' : ''));
    const head = element('button', 'ci-acc-head');
    head.type = 'button';
    head.setAttribute('aria-expanded', open ? 'true' : 'false');
    for (let i = 0; i < headChildren.length; i++) head.appendChild(headChildren[i]);
    head.appendChild(chevron());
    const body = element('div', 'ci-acc-body');
    const inner = element('div', 'ci-acc-inner');
    const content = element('div', 'ci-acc-content');
    inner.appendChild(content);
    body.appendChild(inner);
    head.addEventListener('click', () => {
        const isOpen = item.classList.toggle('open');
        head.setAttribute('aria-expanded', isOpen ? 'true' : 'false');
    });
    item.appendChild(head);
    item.appendChild(body);
    return { item: item, head: head, content: content };
}

function levelValue(states, buildName, buildType, level) {
    if (buildName === 'capital') {
        return {
            value: levelOf(getStateValue(states.build?.energy, buildType), level),
            extra: levelOf(getStateValue(states.build?.defend, buildType), level)
        };
    }
    if (buildName === 'fortress') {
        return { value: levelOf(getStateValue(states.build?.defend, buildType), level), extra: undefined };
    }
    if (buildName === 'bank' || buildName === 'warehouse' || buildName === 'housing') {
        const key = buildName === 'bank' ? 'limit_money' : buildName === 'warehouse' ? 'limit_resources' : 'limit_military';
        const list = getStateValue(getStateValue(states.build?.limit, buildType), key);
        return { value: list ? levelOf(list, level) : undefined, extra: undefined };
    }
    if (buildName === 'logger' || buildName === 'quarry' || buildName === 'metallurgical' || buildName === 'gold') {
        const rows = sortedEntries(getStateValue(states.build?.factory, buildType));
        const list = rows.length ? rows[0][1] : null;
        return { value: list ? levelOf(list, level) : undefined, extra: undefined };
    }
    if (buildName === 'barracks' || buildName === 'tank' || buildName === 'gunner') {
        const rows = sortedEntries(getStateValue(states.build?.unit, buildType));
        const value = rows.length ? levelOf(rows[0][1], level) : undefined;
        const extra = rows.length > 1 ? levelOf(rows[1][1], level) : undefined;
        return { value: value, extra: extra };
    }
    return { value: undefined, extra: undefined };
}

function levelLine(states, buildName, buildType, level) {
    const value = levelValue(states, buildName, buildType, level);
    if (buildName === 'gunner') {
        if (value.value === undefined || value.value === null) return null;
        const nuclear = Number(value.extra) || 0;
        const params = { value: fmtNum(value.value) };
        if (nuclear > 0) params.extra = fmtNum(nuclear);
        return text(nuclear > 0 ? 'cell.lv_gunner' : 'cell.lv_gunner_no', params);
    }
    if (value.value === undefined || value.value === null) return null;
    const params = { value: fmtNum(value.value) };
    if (value.extra !== undefined && value.extra !== null) params.extra = fmtNum(value.extra);
    return text('cell.lv_' + buildName, params);
}

function levelTab(states, buildName, buildType, level, isCurrent) {
    const label = isCurrent
        ? text('cell.info_level_cur', { level: level })
        : text('cell.info_level', { level: level });
    const acc = accordion([element('span', 'ci-acc-name', label)], false);
    acc.item.classList.add('ci-acc-sub');
    const line = levelLine(states, buildName, buildType, level);
    if (line) acc.content.appendChild(element('div', 'ci-guide-line', line));
    const price = getStateValue(getStateValue(states.build?.price, buildType), level);
    if (price) {
        const entries = resourceEntries(states, price);
        acc.content.appendChild(guideRow(
            text('cell.info_price'),
            entries.length ? composeResources(entries) : text('cell.level_price_start')
        ));
    }
    return acc.item;
}

function recruitInfo(states, unitType) {
    const production = states.build?.unit;
    if (!production) return null;
    const names = [];
    const rows = sortedEntries(production);
    for (let i = 0; i < rows.length; i++) {
        const batch = getStateValue(rows[i][1], unitType);
        if (!batch) continue;
        const total = entryCount(batch);
        const open = [];
        for (let level = 1; level <= total; level++) {
            if ((Number(levelOf(batch, level)) || 0) > 0) open.push(level);
        }
        if (!open.length) continue;
        const buildName = getStateValue(states.build?.id_type, rows[i][0]);
        if (!buildName) continue;
        let line = text('cell.build_' + buildName);
        if (open.length < total) {
            line += ' · ' + text('cell.info_levels', { from: open[0], to: open[open.length - 1] });
        }
        names.push(line);
    }
    return names.length ? names.join(', ') : null;
}

function statsTab(states, unitType, stat) {
    const acc = accordion([element('span', 'ci-acc-name', text('cell.info_stats'))], false);
    acc.item.classList.add('ci-acc-sub');
    const content = acc.content;
    if (stat) {
        if (stat.hp !== undefined && stat.hp !== null) content.appendChild(guideRow(text('cell.info_stat_hp'), fmtNum(stat.hp)));
        if (stat.damage !== undefined && stat.damage !== null) content.appendChild(guideRow(text('cell.info_stat_damage'), fmtNum(stat.damage)));
        if (stat.move !== undefined && stat.move !== null) content.appendChild(guideRow(text('cell.info_stat_move'), fmtNum(stat.move)));
        if (stat.distance !== undefined && stat.distance !== null) content.appendChild(guideRow(text('cell.info_stat_distance'), fmtNum(stat.distance)));
    }
    const shellEntries = resourceEntries(states, getStateValue(states.unit?.shell, unitType));
    if (shellEntries.length) {
        const parts = [];
        for (let i = 0; i < shellEntries.length; i++) {
            parts.push(shellEntries[i].amount + ' × ' + text('cell.' + shellEntries[i].name));
        }
        content.appendChild(guideRow(text('cell.info_shell'), parts.join(', ')));
    }
    const limit = getStateValue(states.unit?.limit, unitType);
    if (limit !== undefined && limit !== null) content.appendChild(guideRow(text('cell.info_army_place'), fmtNum(limit)));
    const abilities = [];
    const abilityList = getStateValue(states.unit?.ability, unitType);
    if (abilityList) {
        for (let i = 0; i < abilityList.length; i++) {
            if (typeof abilityList[i] === 'string') abilities.push(abilityList[i]);
        }
    }
    if (stat && stat.build_damage !== undefined && stat.build_damage !== null) abilities.push('build_damage');
    if (abilities.length) {
        content.appendChild(element('div', 'ci-guide-sub', text('cell.info_abilities')));
        for (let i = 0; i < abilities.length; i++) {
            content.appendChild(element('div', 'ci-guide-li', '• ' + text('cell.ab_' + abilities[i])));
        }
    }
    return acc.item;
}

function buildingItem(states, images, buildType, cellName, cellLevel) {
    const name = getStateValue(states.build?.id_type, buildType);
    const prices = getStateValue(states.build?.price, buildType);
    const maxLevel = prices ? entryCount(prices) : 0;
    if (!name || maxLevel < 1) return null;
    const current = name === cellName;
    const acc = accordion([element('span', 'ci-acc-name', text('cell.build_' + name))], current);
    if (current) acc.item.classList.add('ci-acc-cur');
    acc.head.insertBefore(guideIcon(images, name + '1'), acc.head.firstChild);
    acc.content.appendChild(element('p', 'ci-guide-desc', text('cell.desc_' + name)));
    if (name === 'capital') acc.content.appendChild(guideNote(text('cell.info_capital_note'), 'ci-note-warn'));
    for (let level = 1; level <= maxLevel; level++) {
        acc.content.appendChild(levelTab(states, name, buildType, level, current && level === cellLevel));
    }
    const growth = Number(getStateValue(states.build?.growth, buildType)) || 0;
    if (growth > 0) acc.content.appendChild(guideNote(text('cell.info_growth', { growth: fmtNum(growth) })));
    return acc.item;
}

function unitItem(states, images, unitType, cellName) {
    const name = getStateValue(states.unit?.id_type, unitType);
    if (!name) return null;
    const stat = getStateValue(states.unit?.stat, unitType);
    const current = name === cellName;
    const acc = accordion([element('span', 'ci-acc-name', text('cell.unit_' + name))], current);
    if (current) acc.item.classList.add('ci-acc-cur');
    acc.head.insertBefore(guideIcon(images, name + '.png'), acc.head.firstChild);
    acc.content.appendChild(element('p', 'ci-guide-desc', text('cell.udesc_' + name)));
    acc.content.appendChild(statsTab(states, unitType, stat));
    const priceEntries = resourceEntries(states, getStateValue(states.unit?.price, unitType));
    if (priceEntries.length) acc.content.appendChild(guideRow(text('cell.info_price'), composeResources(priceEntries)));
    const growth = Number(getStateValue(states.unit?.growth, unitType)) || 0;
    if (growth > 0) acc.content.appendChild(guideNote(text('cell.info_growth_unit', { growth: fmtNum(growth) })));
    const recruit = recruitInfo(states, unitType);
    if (recruit) acc.content.appendChild(guideRow(text('cell.info_recruited'), recruit));
    return acc.item;
}

function idList(idTypes) {
    const ids = idTypes instanceof Map ? Array.from(idTypes.keys()) : Object.keys(idTypes || {});
    const list = [];
    for (let i = 0; i < ids.length; i++) {
        const id = Number(ids[i]);
        if (Number.isInteger(id)) list.push(id);
    }
    list.sort((a, b) => a - b);
    return list;
}

export function buildCellGuide(cell) {
    const wrap = element('div', 'ci-guide');
    const states = cell && typeof cell === 'object' ? cell.states : null;
    const images = cell?.images || {};
    const cellBuildName = cell?.build_name || null;
    const cellUnitName = cell?.unit_name || null;
    const cellLevel = Number(cell?.build_level) || 1;
    if (cellBuildName && (Number(cell?.build_timer) || 0) > 0) {
        wrap.appendChild(guideNote(text('cell.info_building_off'), 'ci-note-warn'));
    }
    if (!states) {
        wrap.appendChild(guideNote(text('cell.price_error'), 'ci-note-err'));
        return wrap;
    }
    const buildTypes = idList(states.build?.id_type);
    if (buildTypes.length) {
        wrap.appendChild(element('div', 'ci-label', text('cell.info_buildings')));
        const list = element('div', 'ci-guide-list');
        let any = false;
        for (let i = 0; i < buildTypes.length; i++) {
            const item = buildingItem(states, images, buildTypes[i], cellBuildName, cellLevel);
            if (item) {
                list.appendChild(item);
                any = true;
            }
        }
        if (!any) list.appendChild(guideNote(text('cell.price_error'), 'ci-note-err'));
        wrap.appendChild(list);
    }
    const unitTypes = idList(states.unit?.id_type);
    if (unitTypes.length) {
        wrap.appendChild(element('div', 'ci-label', text('cell.info_units')));
        const list = element('div', 'ci-guide-list');
        let any = false;
        for (let i = 0; i < unitTypes.length; i++) {
            const item = unitItem(states, images, unitTypes[i], cellUnitName);
            if (item) {
                list.appendChild(item);
                any = true;
            }
        }
        if (!any) list.appendChild(guideNote(text('cell.price_error'), 'ci-note-err'));
        wrap.appendChild(list);
    }
    return wrap;
}