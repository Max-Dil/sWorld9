// client/js/game/mail.js
import { sendAsyncMessage } from '/js/game/websockets.js';
import { showNotification } from '/js/game/notifications.js';

const EXIT_DURATION = 180;
const SEND_COOLDOWN_MS = 3000;
const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');
const SVG_NS = 'http://www.w3.org/2000/svg';

let overlay = null;
let panel = null;
let listScreen = null;
let chatScreen = null;
let composeScreen = null;
let listEl = null;
let msgsEl = null;
let chatPrice = null;
let inputWrap = null;
let inputEl = null;
let sendBtn = null;
let composeTo = null;
let searchBtn = null;
let resultsEl = null;
let composeBody = null;
let composePrice = null;
let composeSend = null;
let titleEl = null;
let backBtn = null;
let focusTarget = null;
let previousFocus = null;
let restoreBtn = null;
let activeConversation = null;
let activePeer = null;
let closing = false;
let collapsed = false;
let unreadTotal = 0;
let cooldownUntil = 0;
let cooldownTicker = null;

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

function buildMiniIcon() {
    const svg = svgElement('svg', { viewBox: '0 0 26 20', 'aria-hidden': 'true' });
    svg.appendChild(svgElement('rect', { x: 0.5, y: 0.5, width: 25, height: 19, rx: 3, fill: 'none', stroke: '#9a9a9a' }));
    svg.appendChild(svgElement('line', { x1: 9, y1: 3.5, x2: 17, y2: 3.5, stroke: '#9a9a9a', 'stroke-width': 1.5, 'stroke-linecap': 'round' }));
    svg.appendChild(svgElement('rect', { x: 4.5, y: 7, width: 17, height: 9, rx: 1, fill: 'none', stroke: '#e8e8e8' }));
    svg.appendChild(svgElement('path', { d: 'M5.5 8l7.5 4.5L20.5 8', fill: 'none', stroke: '#e8e8e8', 'stroke-width': 1.2 }));
    return svg;
}

function formatTime(ts) {
    if (typeof ts !== 'number' || ts <= 0) return '';
    const d = new Date(ts * 1000);
    return String(d.getHours()).padStart(2, '0') + ':' + String(d.getMinutes()).padStart(2, '0');
}

function updateBadge() {
    const badge = document.getElementById('notif-badge');
    if (!badge) return;
    if (unreadTotal > 0) {
        badge.textContent = unreadTotal > 99 ? '99+' : String(unreadTotal);
        badge.hidden = false;
    } else {
        badge.hidden = true;
    }
}

function showScreen(screen) {
    listScreen.hidden = screen !== listScreen;
    chatScreen.hidden = screen !== chatScreen;
    composeScreen.hidden = screen !== composeScreen;
    backBtn.hidden = screen === listScreen;
}

function chatPreview(chat) {
    if (chat.last_kind === 'attack') {
        return text('mail.attack_preview', { name: chat.peer_name || '' });
    }
    if (chat.last_subject) {
        return chat.last_subject + (chat.last_body ? ': ' + chat.last_body : '');
    }
    return chat.last_body || '';
}

function renderList(data) {
    unreadTotal = data.unread_total || 0;
    updateBadge();
    listEl.replaceChildren();

    const chats = data.chats || [];
    if (chats.length === 0) {
        listEl.appendChild(element('p', 'mail-empty', text('mail.empty')));
        return;
    }

    const frag = document.createDocumentFragment();
    for (let i = 0; i < chats.length; i++) {
        const chat = chats[i];
        const row = element('button', 'mail-chat-row');
        row.type = 'button';

        const head = element('div', 'mail-chat-head');
        head.appendChild(element('span', 'mail-chat-name',
            chat.kind === 'system' ? text('mail.system_name') : (chat.peer_name || text('mail.unknown'))));
        if (chat.unread > 0) head.appendChild(element('span', 'mail-unread', String(chat.unread)));
        row.appendChild(head);

        const preview = chatPreview(chat);
        row.appendChild(element('div', 'mail-chat-preview', preview.length > 80 ? preview.slice(0, 80) + '…' : preview));
        row.appendChild(element('span', 'mail-chat-time', formatTime(chat.last_at)));
        row.addEventListener('click', () => openChat(chat));
        frag.appendChild(row);
    }
    listEl.appendChild(frag);
}

function renderMessage(msg) {
    const wrap = element('div', 'mail-msg');
    if (msg.kind === 'attack') {
        let info = null;
        if (msg.data) {
            try { info = JSON.parse(msg.data); } catch (e) { info = null; }
        }
        const name = msg.from_name || '';
        const body = info && typeof info.x === 'number' && typeof info.y === 'number'
            ? text('mail.attack_message', { name, x: info.x, y: info.y, unit: info.unit_name || '' })
            : text('mail.attack_short', { name });
        wrap.classList.add('mail-msg-attack');
        wrap.appendChild(element('div', 'mail-msg-body', body));
    } else {
        if (msg.subject) wrap.appendChild(element('div', 'mail-msg-subject', msg.subject));
        wrap.appendChild(element('div', 'mail-msg-sender', msg.from_name || text('mail.system_name')));
        wrap.appendChild(element('div', 'mail-msg-body', msg.body || ''));
    }
    wrap.appendChild(element('div', 'mail-msg-time', formatTime(msg.created_at)));
    return wrap;
}

function renderMessages(messages) {
    msgsEl.replaceChildren();
    const frag = document.createDocumentFragment();
    for (let i = 0; i < messages.length; i++) {
        frag.appendChild(renderMessage(messages[i]));
    }
    msgsEl.appendChild(frag);
    msgsEl.scrollTop = msgsEl.scrollHeight;
}

async function loadList() {
    try {
        const response = await sendAsyncMessage('mail_list', { page: 1, limit: 100 });
        renderList(response.data || { chats: [], unread_total: 0 });
    } catch (err) {
        listEl.replaceChildren(element('p', 'mail-empty', text('mail.list_failed')));
    }
}

async function loadChatPrice(peerId) {
    chatPrice.hidden = true;
    if (peerId == null) return;
    try {
        const response = await sendAsyncMessage('mail_price', { recipient: peerId });
        const data = response.data || {};
        chatPrice.textContent = text('mail.cost_value', { cost: data.cost != null ? data.cost : '—' });
        chatPrice.hidden = false;
    } catch (err) {
        chatPrice.hidden = true;
    }
}

async function openChat(chat) {
    activeConversation = chat.conversation_id;
    activePeer = chat.peer_id;
    titleEl.textContent = chat.kind === 'system' ? text('mail.system_name') : (chat.peer_name || text('mail.unknown'));
    showScreen(chatScreen);
    inputWrap.hidden = chat.kind === 'system';
    chatPrice.hidden = true;
    msgsEl.replaceChildren();

    try {
        const response = await sendAsyncMessage('mail_history', {
            conversation_id: chat.conversation_id,
            page: 1,
            limit: 100
        });
        const data = response.data || {};
        activePeer = data.peer_id != null ? data.peer_id : activePeer;
        renderMessages((data.messages || []).slice().reverse());
        sendAsyncMessage('mail_read', { conversation_id: chat.conversation_id }).catch(() => { });
        loadList();
        if (!inputWrap.hidden) loadChatPrice(activePeer);
    } catch (err) {
        msgsEl.replaceChildren(element('p', 'mail-empty', text('mail.history_failed')));
    }
}

function stopCooldown() {
    if (cooldownTicker) {
        clearInterval(cooldownTicker);
        cooldownTicker = null;
    }
    if (sendBtn) {
        sendBtn.disabled = false;
        sendBtn.textContent = text('mail.send');
    }
    if (composeSend) {
        composeSend.disabled = false;
        composeSend.textContent = text('mail.send');
    }
}

function updateCooldown() {
    const left = Math.ceil((cooldownUntil - Date.now()) / 1000);
    if (left <= 0) {
        stopCooldown();
        return;
    }
    const label = String(left);
    if (sendBtn) {
        sendBtn.disabled = true;
        sendBtn.textContent = label;
    }
    if (composeSend) {
        composeSend.disabled = true;
        composeSend.textContent = label;
    }
}

function startCooldown() {
    cooldownUntil = Date.now() + SEND_COOLDOWN_MS;
    updateCooldown();
    if (!cooldownTicker) cooldownTicker = setInterval(updateCooldown, 250);
}

function resumeCooldown() {
    if (cooldownUntil <= Date.now()) return;
    updateCooldown();
    if (!cooldownTicker) cooldownTicker = setInterval(updateCooldown, 250);
}

function isCooldownError(err) {
    return String(err?.message || '') === text('mail.cooldown');
}

async function sendCurrent() {
    const body = inputEl.value.trim();
    if (!body || cooldownUntil > Date.now()) return;
    let recipient = activePeer;
    if (recipient == null) recipient = titleEl.textContent;
    try {
        await sendAsyncMessage('mail_send', { recipient, body });
        inputEl.value = '';
        startCooldown();
        openChat({ conversation_id: activeConversation, kind: 'direct', peer_name: titleEl.textContent });
    } catch (err) {
        if (isCooldownError(err)) startCooldown();
        showNotification(String(err?.message || text('mail.send_failed')), 'error');
    }
}

function hideComposeResults() {
    resultsEl.hidden = true;
    resultsEl.replaceChildren();
}

async function loadComposePrice(userId) {
    composePrice.textContent = '';
    if (userId == null) return;
    try {
        const response = await sendAsyncMessage('mail_price', { recipient: userId });
        const data = response.data || {};
        composePrice.textContent = text('mail.cost_value', { cost: data.cost != null ? data.cost : '—' });
    } catch (err) {
        composePrice.textContent = '';
    }
}

function pickRecipient(user) {
    composeTo.value = user.username;
    hideComposeResults();
    loadComposePrice(user.id);
}

function renderComposeResults(users) {
    resultsEl.replaceChildren();
    const frag = document.createDocumentFragment();
    if (users.length === 0) {
        frag.appendChild(element('p', 'mail-results-note', text('mail.not_found')));
    }
    for (let i = 0; i < users.length; i++) {
        const user = users[i];
        const row = element('button', 'mail-result-row');
        row.type = 'button';
        row.textContent = user.username;
        row.addEventListener('click', () => pickRecipient(user));
        frag.appendChild(row);
    }
    resultsEl.appendChild(frag);
    resultsEl.hidden = false;
}

async function runComposeSearch() {
    const name = composeTo.value.trim();
    if (!name) return;
    try {
        const response = await sendAsyncMessage('mail_search', { name });
        renderComposeResults(Array.isArray(response.data) ? response.data : []);
    } catch (err) {
        resultsEl.replaceChildren(element('p', 'mail-results-note', text('mail.search_failed')));
        resultsEl.hidden = false;
    }
}

function showCompose() {
    composeTo.value = '';
    composeBody.value = '';
    composePrice.textContent = '';
    hideComposeResults();
    titleEl.textContent = text('mail.compose');
    showScreen(composeScreen);
    composeTo.focus({ preventScroll: true });
}

function goBack() {
    if (!chatScreen.hidden) {
        titleEl.textContent = text('mail.title');
        showScreen(listScreen);
        loadList();
    } else if (!composeScreen.hidden) {
        titleEl.textContent = text('mail.title');
        showScreen(listScreen);
    }
}

function restore() {
    if (!overlay || !collapsed) return;
    collapsed = false;
    overlay.classList.remove('mail-hidden');
    if (restoreBtn) {
        restoreBtn.remove();
        restoreBtn = null;
    }
    if (focusTarget) focusTarget.focus({ preventScroll: true });
}

function collapse() {
    if (!overlay || closing || collapsed) return;
    collapsed = true;
    overlay.classList.add('mail-hidden');
    restoreBtn = element('button', 'mail-restore');
    restoreBtn.type = 'button';
    restoreBtn.setAttribute('aria-label', text('mail.restore'));
    restoreBtn.appendChild(buildMiniIcon());
    restoreBtn.addEventListener('click', restore);
    document.body.appendChild(restoreBtn);
}

function buildGrab() {
    const grab = element('button', 'mail-grab');
    grab.type = 'button';
    grab.setAttribute('aria-label', text('mail.collapse'));
    grab.addEventListener('click', collapse);
    return grab;
}

function close() {
    if (!overlay || closing) return;
    closing = true;
    overlay.classList.add('mail-leaving');
    const finish = () => {
        overlay.removeEventListener('pointerdown', handlePointerDown);
        overlay.removeEventListener('keydown', handleKeydown);
        overlay.remove();
        document.documentElement.classList.remove('mail-open');
        overlay = null;
        panel = null;
        listScreen = null;
        chatScreen = null;
        composeScreen = null;
        listEl = null;
        msgsEl = null;
        chatPrice = null;
        inputWrap = null;
        inputEl = null;
        sendBtn = null;
        composeTo = null;
        composeBody = null;
        composePrice = null;
        composeSend = null;
        searchBtn = null;
        resultsEl = null;
        titleEl = null;
        backBtn = null;
        focusTarget = null;
        activeConversation = null;
        activePeer = null;
        if (restoreBtn) {
            restoreBtn.remove();
            restoreBtn = null;
        }
        stopCooldown();
        collapsed = false;
        if (previousFocus && document.contains(previousFocus)) previousFocus.focus({ preventScroll: true });
        previousFocus = null;
    };
    if (reducedMotion.matches) finish();
    else setTimeout(finish, EXIT_DURATION);
}

function handleKeydown(event) {
    if (event.key === 'Escape') {
        event.preventDefault();
        event.stopPropagation();
        if (!chatScreen.hidden || !composeScreen.hidden) goBack();
        else close();
    }
}

function handlePointerDown(event) {
    if (event.target === overlay) close();
}

function open() {
    if (overlay || !document.body) return;
    previousFocus = document.activeElement;
    closing = false;
    collapsed = false;

    overlay = element('div', 'mail-overlay mail-entering');
    panel = element('section', 'mail-panel');
    panel.setAttribute('role', 'dialog');
    panel.setAttribute('aria-modal', 'true');
    panel.setAttribute('aria-labelledby', 'mail-title');
    panel.appendChild(buildGrab());

    const header = element('header', 'mail-header');
    backBtn = element('button', 'mail-back', '‹');
    backBtn.type = 'button';
    backBtn.setAttribute('aria-label', text('mail.back'));
    backBtn.addEventListener('click', goBack);
    header.appendChild(backBtn);

    titleEl = element('h2', 'mail-title', text('mail.title'));
    titleEl.id = 'mail-title';
    header.appendChild(titleEl);

    const closeBtn = element('button', 'mail-close', '×');
    closeBtn.type = 'button';
    closeBtn.setAttribute('aria-label', text('settings.close'));
    closeBtn.addEventListener('click', close);
    focusTarget = closeBtn;
    header.appendChild(closeBtn);
    panel.appendChild(header);

    listScreen = element('div', 'mail-screen');
    const composeBtn = element('button', 'mail-compose-btn', text('mail.compose'));
    composeBtn.type = 'button';
    composeBtn.addEventListener('click', showCompose);
    listScreen.appendChild(composeBtn);
    listEl = element('div', 'mail-list');
    listScreen.appendChild(listEl);

    chatScreen = element('div', 'mail-screen');
    msgsEl = element('div', 'mail-msgs');
    chatScreen.appendChild(msgsEl);
    chatPrice = element('div', 'mail-price');
    chatPrice.hidden = true;
    chatScreen.appendChild(chatPrice);
    inputWrap = element('div', 'mail-input-wrap');
    inputEl = element('input', 'mail-input');
    inputEl.type = 'text';
    inputEl.maxLength = 1000;
    inputEl.placeholder = text('mail.body');
    inputEl.addEventListener('keydown', e => { if (e.key === 'Enter') sendCurrent(); });
    sendBtn = element('button', 'mail-send-btn', text('mail.send'));
    sendBtn.type = 'button';
    sendBtn.addEventListener('click', sendCurrent);
    inputWrap.appendChild(inputEl);
    inputWrap.appendChild(sendBtn);
    chatScreen.appendChild(inputWrap);

    composeScreen = element('div', 'mail-screen');
    const searchRow = element('div', 'mail-search-row');
    composeTo = element('input', 'mail-input');
    composeTo.type = 'text';
    composeTo.maxLength = 64;
    composeTo.placeholder = text('mail.to');
    composeTo.addEventListener('input', hideComposeResults);
    composeTo.addEventListener('keydown', e => {
        if (e.key === 'Enter') {
            e.preventDefault();
            runComposeSearch();
        }
    });
    searchBtn = element('button', 'mail-search-btn', text('mail.search'));
    searchBtn.type = 'button';
    searchBtn.addEventListener('click', runComposeSearch);
    searchRow.appendChild(composeTo);
    searchRow.appendChild(searchBtn);
    composeScreen.appendChild(searchRow);
    resultsEl = element('div', 'mail-results');
    resultsEl.hidden = true;
    composeScreen.appendChild(resultsEl);
    composePrice = element('div', 'mail-price');
    composeBody = element('textarea', 'mail-textarea');
    composeBody.maxLength = 1000;
    composeBody.placeholder = text('mail.body');
    composeSend = element('button', 'mail-send-btn', text('mail.send'));
    composeSend.type = 'button';
    composeSend.addEventListener('click', async () => {
        const recipient = composeTo.value.trim();
        const body = composeBody.value.trim();
        if (!recipient || !body || cooldownUntil > Date.now()) return;
        try {
            const response = await sendAsyncMessage('mail_send', { recipient, body });
            const data = response.data || {};
            composeTo.value = '';
            composeBody.value = '';
            composePrice.textContent = '';
            hideComposeResults();
            startCooldown();
            openChat({
                conversation_id: data.conversation_id,
                kind: 'direct',
                peer_id: data.peer_id,
                peer_name: recipient
            });
        } catch (err) {
            if (isCooldownError(err)) startCooldown();
            showNotification(String(err?.message || text('mail.send_failed')), 'error');
        }
    });
    composeScreen.appendChild(composeTo);
    composeScreen.appendChild(composePrice);
    composeScreen.appendChild(composeBody);
    composeScreen.appendChild(composeSend);

    panel.appendChild(listScreen);
    panel.appendChild(chatScreen);
    panel.appendChild(composeScreen);
    overlay.appendChild(panel);
    overlay.addEventListener('pointerdown', handlePointerDown);
    overlay.addEventListener('keydown', handleKeydown);
    document.body.appendChild(overlay);
    document.documentElement.classList.add('mail-open');

    showScreen(listScreen);
    loadList();
    resumeCooldown();

    requestAnimationFrame(() => {
        overlay.classList.remove('mail-entering');
        if (focusTarget) focusTarget.focus({ preventScroll: true });
    });
}

export function openMail() {
    open();
}

export function onMailNew(push) {
    const conversationId = push && typeof push.conversation_id === 'number' ? push.conversation_id : null;
    if (conversationId == null) return;

    if (overlay && !chatScreen.hidden && activeConversation === conversationId) {
        openChat({ conversation_id: conversationId, kind: push.kind, peer_name: titleEl.textContent });
        return;
    }

    if (overlay) {
        loadList();
        return;
    }

    unreadTotal = unreadTotal + 1;
    updateBadge();
}

export async function refreshBadge() {
    try {
        const response = await sendAsyncMessage('mail_list', { page: 1, limit: 1 });
        unreadTotal = (response.data && response.data.unread_total) || 0;
        updateBadge();
    } catch (err) { }
}