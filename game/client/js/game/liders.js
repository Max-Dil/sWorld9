// client/js/game/liders.js
import { MAIN_URL, sendAsyncMessage } from '/js/game/websockets.js';
import { showNotification } from '/js/game/notifications.js';
import { createPanel, el, svgEl, t } from '/js/game/panels.js';
import { playSfx } from '/js/game/audio.js';

const PANEL_WIDTH = 380;
const MAX_PLACE = 1000000;

let ctrl = null;
let meEl = null;
let meRankEl = null;
let meValueEl = null;
let meCapturedEl = null;
let meNoneEl = null;
let meRankText = '';
let meValueText = '';
let meCapturedText = '';
let listEl = null;
let placeInput = null;
let showBtn = null;
let myId = null;
let myIdRequest = null;
let serverId = null;
let loading = false;
let meRank = null;
const valueFormats = new Map();

function token() {
    return localStorage.getItem('authToken') || sessionStorage.getItem('authToken');
}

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

export function setLeadersServerId(id) {
    if (typeof id === 'number' && id >= 1 && id % 1 === 0) serverId = id;
}

function ensureMyId() {
    if (myId != null || myIdRequest) return;
    myIdRequest = sendAsyncMessage('user_get_data');
    myIdRequest.then(response => {
        const user = response.data;
        if (user && typeof user.id === 'number') myId = user.id;
        myIdRequest = null;
        repaintRows();
    }).catch(() => {
        myIdRequest = null;
    });
}

function repaintRows() {
    if (!listEl) return;
    const rows = listEl.children;
    for (let i = 0; i < rows.length; i++) {
        const row = rows[i];
        if (Number(row.dataset.playerId) === myId) {
            row.classList.add('liders-row-me');
        }
    }
}

async function readJson(response) {
    try {
        return await response.json();
    } catch (err) {
        console.error('[game/client/js/game/liders.js] Error:', err);
        return null;
    }
}

function buildQuery(offset) {
    let query = 'server_id=' + String(serverId);
    if (typeof offset === 'number') query += '&offset=' + String(offset);
    return query;
}

async function fetchBoard(offset) {
    const response = await fetch(MAIN_URL + '/server/liders?' + buildQuery(offset), {
        headers: { 'Authorization': 'Bearer ' + token() }
    });
    const data = await readJson(response);
    if (!response.ok) {
        throw new Error((data && data.code) ? window.i18n.t(data.code) : t('liders.load_failed'));
    }
    if (!data) throw new Error(t('liders.load_failed'));
    return data;
}

function renderMe(me) {
    meEl.hidden = false;
    if (!me) {
        meRank = null;
        meNoneEl.hidden = false;
        meRankEl.hidden = true;
        meValueEl.hidden = true;
        meCapturedEl.hidden = true;
        return;
    }
    meRank = me.rank;
    meNoneEl.hidden = true;
    meRankEl.hidden = false;
    meValueEl.hidden = false;
    meCapturedEl.hidden = false;
    meRankEl.textContent = meRankText.replace('{rank}', formatNumber(me.rank));
    meValueEl.textContent = meValueText.replace('{value}', formatNumber(me.value));
    meCapturedEl.textContent = meCapturedText.replace('{count}', formatNumber(me.captured_territories));
}

function buildRow(player) {
    const row = el('div', 'liders-row');
    row.dataset.playerId = String(player.player_id);
    if ((myId != null && player.player_id === myId) || player.rank === meRank) row.classList.add('liders-row-me');
    row.appendChild(el('span', 'liders-col-rank', String(player.rank)));
    row.appendChild(el('span', 'liders-col-name', player.username || t('liders.unknown')));
    row.appendChild(el('span', 'liders-col-value', formatNumber(player.value)));
    row.appendChild(el('span', 'liders-col-captured', String(typeof player.captured_territories === 'number' ? player.captured_territories : 0)));
    return row;
}

function buildHead() {
    const head = el('div', 'liders-row liders-head');
    head.appendChild(el('span', 'liders-col-rank', t('liders.col_rank')));
    head.appendChild(el('span', 'liders-col-name', t('liders.col_player')));
    head.appendChild(el('span', 'liders-col-value', t('liders.col_value')));
    head.appendChild(el('span', 'liders-col-captured', t('liders.col_captured')));
    return head;
}

function renderRows(data) {
    listEl.replaceChildren();
    const players = (data && data.players) || [];
    if (!players.length) {
        listEl.appendChild(el('p', 'liders-empty', t('liders.empty')));
        return;
    }
    const frag = document.createDocumentFragment();
    for (let i = 0; i < players.length; i++) {
        frag.appendChild(buildRow(players[i]));
    }
    listEl.appendChild(frag);
}

function renderLoading() {
    listEl.replaceChildren();
    listEl.appendChild(el('p', 'liders-loading', t('game.loading')));
}

function showFromPlace() {
    if (loading) return;
    const place = parseInt(placeInput.value, 10);
    if (!Number.isInteger(place) || place < 1 || place > MAX_PLACE) {
        showNotification(t('liders.place_invalid'), 'warning');
        return;
    }
    playSfx('sfx_tab');
    load(place);
}

async function load(offset) {
    if (!serverId) {
        renderMe(null);
        listEl.replaceChildren();
        listEl.appendChild(el('p', 'liders-empty', t('liders.empty')));
        showNotification(t('liders.server_missing'), 'error');
        return;
    }
    loading = true;
    if (showBtn) showBtn.disabled = true;
    renderLoading();
    try {
        const data = await fetchBoard(offset);
        renderMe(data.me);
        renderRows(data);
    } catch (err) {
        console.error('[game/client/js/game/liders.js] Error:', err);
        meRank = null;
        renderMe(null);
        listEl.replaceChildren();
        listEl.appendChild(el('p', 'liders-empty', t('liders.empty')));
        showNotification(String(err && err.message || t('liders.load_failed')), 'error');
    } finally {
        loading = false;
        if (showBtn) showBtn.disabled = false;
    }
}

function glyph() {
    return [
        svgEl('rect', { x: 3.5, y: 11.5, width: 5.5, height: 6.5, rx: 0.8, fill: '#6f6f6f' }),
        svgEl('rect', { x: 10.2, y: 6.5, width: 5.6, height: 11.5, rx: 0.8, fill: '#e8e8e8' }),
        svgEl('rect', { x: 17, y: 9.5, width: 5.5, height: 8.5, rx: 0.8, fill: '#9a9a9a' }),
        svgEl('rect', { x: 3.5, y: 16.8, width: 19, height: 1.6, rx: 0.8, fill: '#565656' }),
        svgEl('circle', { cx: 13, cy: 3.4, r: 1.7, fill: '#f0b35a' })
    ];
}

function resetState() {
    ctrl = null;
    meEl = null;
    meRankEl = null;
    meValueEl = null;
    meCapturedEl = null;
    meNoneEl = null;
    listEl = null;
    placeInput = null;
    showBtn = null;
    meRank = null;
    loading = false;
}

function open() {
    if (ctrl || !document.body) return;
    ctrl = createPanel({
        width: PANEL_WIDTH,
        title: t('liders.title'),
        subtitle: t('liders.subtitle'),
        id: 'liders-title',
        scene: 'leaders',
        glyph,
        onClose: resetState
    });
    const panel = ctrl.panel;

    const screen = el('div', 'panel-screen liders-screen');
    meEl = el('div', 'liders-me');
    meEl.hidden = true;
    meNoneEl = el('p', 'liders-me-none', t('liders.me_none'));
    meRankEl = el('span', 'liders-me-rank', '');
    meValueEl = el('span', 'liders-me-value', '');
    meCapturedEl = el('span', 'liders-me-captured', '');
    meRankText = t('liders.me_rank');
    meValueText = t('liders.me_value');
    meCapturedText = t('liders.me_captured');
    meEl.appendChild(meNoneEl);
    meEl.appendChild(meRankEl);
    meEl.appendChild(meValueEl);
    meEl.appendChild(meCapturedEl);
    screen.appendChild(meEl);

    const toolbar = el('div', 'liders-toolbar');
    placeInput = el('input', 'liders-input');
    placeInput.type = 'text';
    placeInput.inputMode = 'numeric';
    placeInput.maxLength = 7;
    placeInput.placeholder = t('liders.place_placeholder');
    placeInput.setAttribute('aria-label', t('liders.show_from'));
    placeInput.autocomplete = 'off';
    placeInput.addEventListener('keydown', e => {
        if (e.key === 'Enter') {
            e.preventDefault();
            showFromPlace();
        }
    });
    showBtn = el('button', 'liders-show-btn', t('liders.show'));
    showBtn.type = 'button';
    showBtn.addEventListener('click', showFromPlace);
    toolbar.appendChild(placeInput);
    toolbar.appendChild(showBtn);
    screen.appendChild(toolbar);

    const table = el('div', 'liders-table');
    table.appendChild(buildHead());
    listEl = el('div', 'liders-list');
    listEl.appendChild(el('p', 'liders-loading', t('game.loading')));
    table.appendChild(listEl);
    screen.appendChild(table);

    panel.appendChild(screen);

    ctrl.focus(ctrl.closeButton);
    ctrl.open();

    ensureMyId();
    load(null);
}

export function openLeaders() {
    open();
}