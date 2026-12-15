// client/js/game/pacts.js
import { sendAsyncMessage } from '/js/game/websockets.js';
import { showNotification } from '/js/game/notifications.js';
import { createPanel, el, appendEnergyCost, svgEl, t } from '/js/game/panels.js';
import { playSfx, playStinger } from '/js/game/audio.js';

const PANEL_WIDTH = 420;
const ENERGY_COST = 1;
const MAX_NAME = 64;
const DAYS = [1, 3, 7];

let ctrl = null;
let screenMain = null;
let activeListEl = null;
let incomingListEl = null;
let outgoingListEl = null;
let searchResultsEl = null;
let searchInput = null;
let searchBtn = null;
let daysBtns = [];
let activeDays = DAYS[0];
let loading = false;
let searching = false;
let sending = false;

const formatters = new Map();
const dateFormatters = new Map();

function formatter() {
    const locale = window.i18n && window.i18n.lang === 'ru' ? 'ru-RU' : 'en-US';
    let f = formatters.get(locale);
    if (!f) {
        f = new Intl.NumberFormat(locale);
        formatters.set(locale, f);
    }
    return f;
}

function fmt(value) {
    if (typeof value !== 'number') return '0';
    return formatter().format(value);
}

function dateFormatter() {
    const locale = window.i18n && window.i18n.lang === 'ru' ? 'ru-RU' : 'en-US';
    let f = dateFormatters.get(locale);
    if (!f) {
        f = new Intl.DateTimeFormat(locale, { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' });
        dateFormatters.set(locale, f);
    }
    return f;
}

function formatEnd(ts) {
    if (typeof ts !== 'number' || ts <= 0) return '';
    return dateFormatter().format(new Date(ts * 1000));
}

function setEnabled(btn, enabled) {
    if (btn) btn.disabled = !enabled;
}

function glyph() {
    return [
        svgEl('path', { d: 'M8.5 15.5l-3.5-3.5 4.5-4.5h5l2 2h3', fill: 'none', stroke: 'currentColor', 'stroke-width': 1.5 }),
        svgEl('path', { d: 'M3.5 12h5l2 2 5-5 4.5 4.5-4.5 4.5-2.5-2.5', fill: 'none', stroke: 'currentColor', 'stroke-width': 1.5 }),
        svgEl('circle', { cx: 13, cy: 6.5, r: 1.6, fill: '#e8e8e8' })
    ];
}

function buildDaysButton(days) {
    const btn = el('button', 'pacts-days-btn', t('pacts.days_' + days));
    btn.type = 'button';
    btn.dataset.days = String(days);
    btn.classList.toggle('active', days === activeDays);
    btn.addEventListener('click', () => {
        activeDays = days;
        for (let i = 0; i < daysBtns.length; i++) {
            daysBtns[i].classList.toggle('active', Number(daysBtns[i].dataset.days) === days);
        }
    });
    return btn;
}

async function sendPact(playerId, btn) {
    if (sending) return;
    setEnabled(btn, false);
    sending = true;
    try {
        await sendAsyncMessage('pact_create', { target_id: playerId, days: activeDays });
        showNotification(t('pacts.sent'), 'success', { silent: true });
        playSfx('sfx_ui_confirm');
        if (btn && btn.closest('.pacts-row')) btn.closest('.pacts-row').remove();
        if (searchResultsEl && !searchResultsEl.querySelector('.pacts-row')) {
            searchResultsEl.replaceChildren();
            searchResultsEl.appendChild(el('p', 'pacts-empty', t('pacts.empty_search')));
        }
    } catch (err) {
        console.error('[game/client/js/game/pacts.js] Error:', err);
        showNotification(String(err && err.message || t('pacts.create_failed')), 'error');
        setEnabled(btn, true);
    }
    sending = false;
}

function buildSearchRow(player) {
    const row = el('div', 'pacts-row');

    const info = el('div', 'pacts-row-info');
    info.appendChild(el('span', 'pacts-row-name', player.username || t('pacts.unknown')));
    info.appendChild(el('span', 'pacts-row-sub', 'ID ' + fmt(player.id)));
    row.appendChild(info);

    const sendBtn = el('button', 'pacts-btn pacts-btn-primary pacts-row-btn', t('pacts.send'));
    sendBtn.type = 'button';
    appendEnergyCost(sendBtn, ENERGY_COST);
    sendBtn.addEventListener('click', () => sendPact(player.id, sendBtn));
    row.appendChild(sendBtn);

    return row;
}

async function runSearch() {
    if (searching || !searchResultsEl) return;
    const name = searchInput ? String(searchInput.value || '').trim() : '';
    if (!name) return;

    searching = true;
    setEnabled(searchBtn, false);
    searchResultsEl.replaceChildren();
    searchResultsEl.appendChild(el('p', 'pacts-empty', t('game.loading')));

    try {
        const response = await sendAsyncMessage('pact_search', { name: name.slice(0, MAX_NAME) });
        const players = response && Array.isArray(response.data) ? response.data : [];
        searchResultsEl.replaceChildren();

        if (!players.length) {
            searchResultsEl.appendChild(el('p', 'pacts-empty', t('pacts.empty_search')));
            return;
        }

        const frag = document.createDocumentFragment();
        for (let i = 0; i < players.length; i++) {
            frag.appendChild(buildSearchRow(players[i]));
        }
        searchResultsEl.appendChild(frag);
    } catch (err) {
        console.error('[game/client/js/game/pacts.js] Error:', err);
        searchResultsEl.replaceChildren();
        searchResultsEl.appendChild(el('p', 'pacts-empty', t('pacts.empty_search')));
        showNotification(String(err && err.message || t('pacts.search_failed')), 'error');
    } finally {
        setEnabled(searchBtn, true);
        searching = false;
    }
}

function buildActiveRow(pact) {
    const row = el('div', 'pacts-row');

    const info = el('div', 'pacts-row-info');
    info.appendChild(el('span', 'pacts-row-name', pact.username || t('pacts.unknown')));
    info.appendChild(el('span', 'pacts-row-sub', t('pacts.days_short', { count: fmt(pact.days) })));
    row.appendChild(info);

    row.appendChild(el('span', 'pacts-row-end', t('pacts.ends_at', { date: formatEnd(pact.expires_at) })));

    return row;
}

async function loadActive() {
    if (!activeListEl) return;
    activeListEl.replaceChildren();
    activeListEl.appendChild(el('p', 'pacts-empty', t('game.loading')));

    try {
        const response = await sendAsyncMessage('pact_active');
        const pacts = response && Array.isArray(response.data) ? response.data : [];
        activeListEl.replaceChildren();

        if (!pacts.length) {
            activeListEl.appendChild(el('p', 'pacts-empty', t('pacts.empty_active')));
            return;
        }

        const frag = document.createDocumentFragment();
        for (let i = 0; i < pacts.length; i++) {
            frag.appendChild(buildActiveRow(pacts[i]));
        }
        activeListEl.appendChild(frag);
    } catch (err) {
        console.error('[game/client/js/game/pacts.js] Error:', err);
        activeListEl.replaceChildren();
        activeListEl.appendChild(el('p', 'pacts-empty', t('pacts.empty_active')));
        showNotification(String(err && err.message || t('pacts.active_failed')), 'error');
    }
}

async function acceptRequest(requestId, btn) {
    if (loading) return;
    setEnabled(btn, false);
    loading = true;
    try {
        await sendAsyncMessage('pact_accept', { pact_id: requestId });
        showNotification(t('pacts.accepted'), 'success', { silent: true });
        playStinger('stg_claim');
        await loadRequests();
    } catch (err) {
        console.error('[game/client/js/game/pacts.js] Error:', err);
        showNotification(String(err && err.message || t('pacts.accept_failed')), 'error');
        setEnabled(btn, true);
    }
    loading = false;
}

async function declineRequest(requestId, btn) {
    if (loading) return;
    setEnabled(btn, false);
    loading = true;
    try {
        await sendAsyncMessage('pact_decline', { pact_id: requestId });
        showNotification(t('pacts.declined'), 'success');
        await loadRequests();
    } catch (err) {
        console.error('[game/client/js/game/pacts.js] Error:', err);
        showNotification(String(err && err.message || t('pacts.decline_failed')), 'error');
        setEnabled(btn, true);
    }
    loading = false;
}

function buildIncomingRow(request) {
    const row = el('div', 'pacts-row');

    const info = el('div', 'pacts-row-info');
    info.appendChild(el('span', 'pacts-row-name', request.username || t('pacts.unknown')));
    info.appendChild(el('span', 'pacts-row-sub', t('pacts.days_short', { count: fmt(request.days) })));
    row.appendChild(info);

    const actions = el('div', 'pacts-row-actions');

    const acceptBtn = el('button', 'pacts-btn pacts-btn-primary', t('pacts.accept'));
    acceptBtn.type = 'button';
    appendEnergyCost(acceptBtn, ENERGY_COST);
    acceptBtn.addEventListener('click', () => acceptRequest(request.id, acceptBtn));
    actions.appendChild(acceptBtn);

    const declineBtn = el('button', 'pacts-btn pacts-btn-danger', t('pacts.decline'));
    declineBtn.type = 'button';
    declineBtn.addEventListener('click', () => declineRequest(request.id, declineBtn));
    actions.appendChild(declineBtn);

    row.appendChild(actions);

    return row;
}

function buildOutgoingRow(request) {
    const row = el('div', 'pacts-row');

    const info = el('div', 'pacts-row-info');
    info.appendChild(el('span', 'pacts-row-name', request.username || t('pacts.unknown')));
    info.appendChild(el('span', 'pacts-row-sub', t('pacts.days_short', { count: fmt(request.days) })));
    row.appendChild(info);

    const declined = request.status === 'declined';
    row.appendChild(el('span', declined ? 'pacts-status pacts-status-declined' : 'pacts-status',
        declined ? t('pacts.status_declined') : t('pacts.status_pending')));

    return row;
}

async function loadRequests() {
    if (!incomingListEl || !outgoingListEl) return;
    incomingListEl.replaceChildren();
    incomingListEl.appendChild(el('p', 'pacts-empty', t('game.loading')));
    outgoingListEl.replaceChildren();
    outgoingListEl.appendChild(el('p', 'pacts-empty', t('game.loading')));

    let incomingData = null;
    let outgoingData = null;

    try {
        const response = await sendAsyncMessage('pact_incoming');
        incomingData = response && Array.isArray(response.data) ? response.data : [];
    } catch (err) {
        console.error('[game/client/js/game/pacts.js] Error:', err);
        showNotification(String(err && err.message || t('pacts.incoming_failed')), 'error');
    }

    try {
        const response = await sendAsyncMessage('pact_outgoing');
        outgoingData = response && Array.isArray(response.data) ? response.data : [];
    } catch (err) {
        console.error('[game/client/js/game/pacts.js] Error:', err);
        showNotification(String(err && err.message || t('pacts.outgoing_failed')), 'error');
    }

    const incoming = Array.isArray(incomingData) ? incomingData : [];
    const outgoing = Array.isArray(outgoingData) ? outgoingData : [];

    incomingListEl.replaceChildren();

    if (!incoming.length) {
        incomingListEl.appendChild(el('p', 'pacts-empty', t('pacts.empty_incoming')));
    } else {
        const frag = document.createDocumentFragment();
        for (let i = 0; i < incoming.length; i++) {
            frag.appendChild(buildIncomingRow(incoming[i]));
        }
        incomingListEl.appendChild(frag);
    }

    outgoingListEl.replaceChildren();

    if (!outgoing.length) {
        outgoingListEl.appendChild(el('p', 'pacts-empty', t('pacts.empty_outgoing')));
    } else {
        const frag = document.createDocumentFragment();
        for (let i = 0; i < outgoing.length; i++) {
            frag.appendChild(buildOutgoingRow(outgoing[i]));
        }
        outgoingListEl.appendChild(frag);
    }
}

function switchTab(tabName) {
    playSfx('sfx_tab');
    const panes = screenMain.querySelectorAll('[data-role]');
    for (const pane of panes) {
        const role = pane.dataset.role;
        if (role.endsWith('-pane')) {
            const name = role.slice(0, role.length - 5);
            pane.hidden = name !== tabName;
        }
    }

    const tabBtns = screenMain.querySelectorAll('.pacts-tab');
    for (const btn of tabBtns) {
        btn.classList.toggle('active', btn.dataset.tab === tabName);
    }

    if (tabName === 'active') loadActive();
    if (tabName === 'requests') loadRequests();
}

function buildMainScreen() {
    screenMain = el('div', 'panel-screen pacts-screen');

    const tabs = el('div', 'pacts-tabs');
    const tabsSpec = [
        { name: 'active', key: 'pacts.tab_active' },
        { name: 'requests', key: 'pacts.tab_requests' },
        { name: 'new', key: 'pacts.tab_new' }
    ];

    for (let i = 0; i < tabsSpec.length; i++) {
        const tabBtn = el('button', 'pacts-tab', t(tabsSpec[i].key));
        tabBtn.type = 'button';
        tabBtn.dataset.tab = tabsSpec[i].name;
        if (i === 0) tabBtn.classList.add('active');
        tabBtn.addEventListener('click', () => switchTab(tabsSpec[i].name));
        tabs.appendChild(tabBtn);
    }

    screenMain.appendChild(tabs);

    const activePane = el('div', 'pacts-pane');
    activePane.dataset.role = 'active-pane';
    activePane.appendChild(el('p', 'pacts-note', t('pacts.note_active')));
    activeListEl = el('div', 'pacts-list');
    activeListEl.appendChild(el('p', 'pacts-empty', t('game.loading')));
    activePane.appendChild(activeListEl);
    screenMain.appendChild(activePane);

    const requestsPane = el('div', 'pacts-pane');
    requestsPane.dataset.role = 'requests-pane';
    requestsPane.hidden = true;
    requestsPane.appendChild(el('div', 'pacts-section-head', t('pacts.incoming_title')));
    incomingListEl = el('div', 'pacts-list');
    requestsPane.appendChild(incomingListEl);
    requestsPane.appendChild(el('div', 'pacts-section-head', t('pacts.outgoing_title')));
    outgoingListEl = el('div', 'pacts-list');
    requestsPane.appendChild(outgoingListEl);
    screenMain.appendChild(requestsPane);

    const newPane = el('div', 'pacts-pane');
    newPane.dataset.role = 'new-pane';
    newPane.hidden = true;
    newPane.appendChild(el('p', 'pacts-note', t('pacts.note_new')));

    const days = el('div', 'pacts-days');
    daysBtns = [];
    for (let i = 0; i < DAYS.length; i++) {
        const btn = buildDaysButton(DAYS[i]);
        days.appendChild(btn);
        daysBtns.push(btn);
    }
    newPane.appendChild(days);

    const toolbar = el('div', 'pacts-toolbar');
    searchInput = el('input', 'pacts-search');
    searchInput.type = 'text';
    searchInput.maxLength = MAX_NAME;
    searchInput.placeholder = t('pacts.search_placeholder');
    searchInput.setAttribute('aria-label', t('pacts.search_placeholder'));
    searchInput.addEventListener('keydown', function (event) {
        if (event.key === 'Enter') {
            event.preventDefault();
            runSearch();
        }
    });
    toolbar.appendChild(searchInput);

    searchBtn = el('button', 'pacts-btn', t('pacts.search'));
    searchBtn.type = 'button';
    searchBtn.addEventListener('click', runSearch);
    toolbar.appendChild(searchBtn);
    newPane.appendChild(toolbar);

    searchResultsEl = el('div', 'pacts-list');
    newPane.appendChild(searchResultsEl);
    screenMain.appendChild(newPane);
}

function resetState() {
    ctrl = null;
    screenMain = null;
    activeListEl = null;
    incomingListEl = null;
    outgoingListEl = null;
    searchResultsEl = null;
    searchInput = null;
    searchBtn = null;
    daysBtns = [];
    activeDays = DAYS[0];
    loading = false;
    searching = false;
    sending = false;
}

function open() {
    if (ctrl || !document.body) return;
    ctrl = createPanel({
        width: PANEL_WIDTH,
        title: t('pacts.title'),
        subtitle: t('pacts.subtitle'),
        id: 'pacts-title',
        scene: 'pacts',
        glyph,
        onClose: resetState
    });

    buildMainScreen();
    ctrl.panel.appendChild(screenMain);
    ctrl.focus(ctrl.closeButton);
    ctrl.open();

    loadActive();
}

export function openPacts() {
    open();
}