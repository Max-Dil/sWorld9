// client/js/game/vassals.js
import { sendAsyncMessage } from '/js/game/websockets.js';
import { showNotification } from '/js/game/notifications.js';
import { createPanel, el, svgEl, t } from '/js/game/panels.js';
import { openMailTo } from '/js/game/mail.js';
import { playSfx } from '/js/game/audio.js';

const PANEL_WIDTH = 380;
const MAX_TAX = 20;

let ctrl = null;
let statsTerritoriesEl = null;
let statsPlayersEl = null;
let statsTerritoriesText = '';
let statsPlayersText = '';
let listEl = null;
let loading = false;
let taxOptions = '';
const valueFormats = new Map();

function valueFormatter() {
    const locale = window.i18n && window.i18n.lang === 'ru' ? 'ru-RU' : 'en-US';
    let f = valueFormats.get(locale);
    if (!f) {
        f = new Intl.NumberFormat(locale);
        valueFormats.set(locale, f);
    }
    return f;
}

function formatNumber(value) {
    if (typeof value !== 'number') return '0';
    return valueFormatter().format(value);
}

function buildTaxOptions() {
    if (taxOptions) return;
    let html = '';
    for (let i = 0; i <= MAX_TAX; i++) {
        html += '<option value="' + i + '">' + i + '%</option>';
    }
    taxOptions = html;
}

function writeIcon() {
    const svg = svgEl('svg', { viewBox: '0 0 24 24', 'aria-hidden': 'true' });
    svg.appendChild(svgEl('rect', { x: 3.5, y: 5.5, width: 17, height: 13, rx: 1.5, fill: 'none', stroke: 'currentColor', 'stroke-width': 1.5 }));
    svg.appendChild(svgEl('path', { d: 'M4.5 7l7.5 5 7.5-5', fill: 'none', stroke: 'currentColor', 'stroke-width': 1.5 }));
    return svg;
}

async function applyTax(select) {
    if (loading) return;
    const row = select.closest('.vassals-row');
    if (!row) return;
    const vassalId = parseInt(row.dataset.playerId, 10);
    const tax = parseInt(select.value, 10);
    if (!Number.isInteger(vassalId) || !Number.isInteger(tax) || tax < 0 || tax > MAX_TAX) return;
    select.disabled = true;
    try {
        await sendAsyncMessage('vassal_tax', { vassal_id: vassalId, tax: tax });
        row.dataset.tax = String(tax);
        showNotification(t('vassals.tax_saved'), 'success', { silent: true });
        playSfx('sfx_toggle');
    } catch (err) {
        console.error('[game/client/js/game/vassals.js] Error:', err);
        select.value = row.dataset.tax || String(MAX_TAX);
        showNotification(String(err?.message || t('vassals.tax_failed')), 'error');
    }
    select.disabled = false;
}

function buildRow(vassal) {
    const row = el('div', 'vassals-row');
    row.dataset.playerId = String(vassal.player_id);
    row.dataset.tax = String(vassal.tax);

    const player = el('div', 'vassals-col-player');
    const dot = el('i', vassal.online ? 'vassals-dot vassals-dot-online' : 'vassals-dot');
    dot.setAttribute('aria-hidden', 'true');
    player.appendChild(dot);
    player.appendChild(el('span', 'vassals-name', vassal.username || t('vassals.unknown')));
    player.title = vassal.online ? t('vassals.online') : t('vassals.offline');
    row.appendChild(player);

    row.appendChild(el('span', 'vassals-col-territories', formatNumber(vassal.territories)));

    const select = el('select', 'vassals-tax-select');
    select.innerHTML = taxOptions;
    select.value = String(vassal.tax);
    select.setAttribute('aria-label', t('vassals.col_tax'));
    select.addEventListener('change', () => applyTax(select));
    row.appendChild(select);

    const write = el('button', 'vassals-write-btn');
    write.type = 'button';
    write.setAttribute('aria-label', t('vassals.write'));
    write.title = t('vassals.write');
    write.appendChild(writeIcon());
    write.addEventListener('click', () => openMailTo(vassal.player_id, vassal.username));
    row.appendChild(write);

    return row;
}

function buildHead() {
    const head = el('div', 'vassals-row vassals-head');
    head.appendChild(el('span', 'vassals-col-player', t('vassals.col_player')));
    head.appendChild(el('span', 'vassals-col-territories', t('vassals.col_territories')));
    head.appendChild(el('span', 'vassals-col-tax', t('vassals.col_tax')));
    head.appendChild(el('span', 'vassals-col-actions'));
    return head;
}

function renderStats(data) {
    const total = data && typeof data.total === 'number' ? data.total : 0;
    const players = data && Array.isArray(data.vassals) ? data.vassals.length : 0;
    statsTerritoriesEl.textContent = statsTerritoriesText.replace('{count}', formatNumber(total));
    statsPlayersEl.textContent = statsPlayersText.replace('{count}', formatNumber(players));
}

function renderRows(data) {
    listEl.replaceChildren();
    const vassals = (data && data.vassals) || [];
    if (!vassals.length) {
        listEl.appendChild(el('p', 'vassals-empty', t('vassals.empty')));
        return;
    }
    const frag = document.createDocumentFragment();
    for (let i = 0; i < vassals.length; i++) {
        frag.appendChild(buildRow(vassals[i]));
    }
    listEl.appendChild(frag);
}

function renderLoading() {
    listEl.replaceChildren();
    listEl.appendChild(el('p', 'vassals-loading', t('game.loading')));
}

async function load() {
    if (loading) return;
    loading = true;
    renderLoading();
    try {
        const response = await sendAsyncMessage('vassal_list');
        renderStats(response.data || {});
        renderRows(response.data);
    } catch (err) {
        console.error('[game/client/js/game/vassals.js] Error:', err);
        renderStats({});
        listEl.replaceChildren();
        listEl.appendChild(el('p', 'vassals-empty', t('vassals.empty')));
        showNotification(String(err && err.message || t('vassals.load_failed')), 'error');
    } finally {
        loading = false;
    }
}

function glyph() {
    return [
        svgEl('rect', { x: 5.5, y: 3.5, width: 2, height: 16, rx: 0.8, fill: '#9a9a9a' }),
        svgEl('path', { d: 'M7.5 4.5h11l-3 3.5 3 3.5h-11z', fill: '#e8e8e8' }),
        svgEl('circle', { cx: 16.5, cy: 16.5, r: 2, fill: '#f0b35a' })
    ];
}

function resetState() {
    ctrl = null;
    statsTerritoriesEl = null;
    statsPlayersEl = null;
    listEl = null;
    loading = false;
}

function open() {
    if (ctrl || !document.body) return;
    buildTaxOptions();
    ctrl = createPanel({
        width: PANEL_WIDTH,
        title: t('vassals.title'),
        subtitle: t('vassals.subtitle'),
        id: 'vassals-title',
        scene: 'vassals',
        glyph,
        onClose: resetState
    });
    const panel = ctrl.panel;

    const screen = el('div', 'panel-screen vassals-screen');
    const stats = el('div', 'vassals-stats');
    statsTerritoriesEl = el('span', 'vassals-stat', '');
    statsPlayersEl = el('span', 'vassals-stat', '');
    statsTerritoriesText = t('vassals.stat_territories');
    statsPlayersText = t('vassals.stat_players');
    statsTerritoriesEl.textContent = statsTerritoriesText.replace('{count}', '0');
    statsPlayersEl.textContent = statsPlayersText.replace('{count}', '0');
    stats.appendChild(statsTerritoriesEl);
    stats.appendChild(statsPlayersEl);
    screen.appendChild(stats);

    const table = el('div', 'vassals-table');
    table.appendChild(buildHead());
    listEl = el('div', 'vassals-list');
    listEl.appendChild(el('p', 'vassals-loading', t('game.loading')));
    table.appendChild(listEl);
    screen.appendChild(table);

    panel.appendChild(screen);

    ctrl.focus(ctrl.closeButton);
    ctrl.open();

    load();
}

export function openVassals() {
    open();
}