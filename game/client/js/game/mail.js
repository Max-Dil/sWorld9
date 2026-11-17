// client/js/game/mail.js
import { sendAsyncMessage } from '/js/game/websockets.js';
import { showNotification } from '/js/game/notifications.js';
import { createPanel, el, svgEl, t } from '/js/game/panels.js';

const SEND_COOLDOWN_MS = 3000;

let ctrl = null;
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
let activeConversation = null;
let activePeer = null;
let unreadTotal = 0;
let cooldownUntil = 0;
let cooldownTicker = null;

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

function chatPreview(chat) {
    if (chat.last_kind === 'attack') {
        return t('mail.attack_preview', { name: chat.peer_name || '' });
    }
    if (chat.last_subject) {
        return chat.last_subject + (chat.last_body ? ': ' + chat.last_body : '');
    }
    return chat.last_body || '';
}

function formatTime(ts) {
    if (typeof ts !== 'number' || ts <= 0) return '';
    const d = new Date(ts * 1000);
    return String(d.getHours()).padStart(2, '0') + ':' + String(d.getMinutes()).padStart(2, '0');
}

function renderList(data) {
    unreadTotal = data.unread_total || 0;
    updateBadge();
    listEl.replaceChildren();

    const chats = data.chats || [];
    if (chats.length === 0) {
        listEl.appendChild(el('p', 'mail-empty', t('mail.empty')));
        return;
    }

    const frag = document.createDocumentFragment();
    for (let i = 0; i < chats.length; i++) {
        const chat = chats[i];
        const row = el('button', 'mail-chat-row');
        row.type = 'button';

        const head = el('div', 'mail-chat-head');
        head.appendChild(el('span', 'mail-chat-name',
            chat.kind === 'system' ? t('mail.system_name') : (chat.peer_name || t('mail.unknown'))));
        if (chat.unread > 0) head.appendChild(el('span', 'mail-unread', String(chat.unread)));
        row.appendChild(head);

        const preview = chatPreview(chat);
        row.appendChild(el('div', 'mail-chat-preview', preview.length > 80 ? preview.slice(0, 80) + '…' : preview));
        row.appendChild(el('span', 'mail-chat-time', formatTime(chat.last_at)));
        row.addEventListener('click', () => openChat(chat));
        frag.appendChild(row);
    }
    listEl.appendChild(frag);
}

function renderMessage(msg) {
    const wrap = el('div', 'mail-msg');
    if (msg.kind === 'attack') {
        let info = null;
        if (msg.data) {
            try { info = JSON.parse(msg.data); } catch (e) { info = null; }
        }
        const name = msg.from_name || '';
        const body = info && typeof info.x === 'number' && typeof info.y === 'number'
            ? t('mail.attack_message', { name, x: info.x, y: info.y, unit: info.unit_name || '' })
            : t('mail.attack_short', { name });
        wrap.classList.add('mail-msg-attack');
        wrap.appendChild(el('div', 'mail-msg-body', body));
    } else {
        if (msg.subject) wrap.appendChild(el('div', 'mail-msg-subject', msg.subject));
        wrap.appendChild(el('div', 'mail-msg-sender', msg.from_name || t('mail.system_name')));
        wrap.appendChild(el('div', 'mail-msg-body', msg.body || ''));
    }
    wrap.appendChild(el('div', 'mail-msg-time', formatTime(msg.created_at)));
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
        if (listEl) listEl.replaceChildren(el('p', 'mail-empty', t('mail.list_failed')));
    }
}

async function loadChatPrice(peerId) {
    chatPrice.hidden = true;
    if (peerId == null) return;
    try {
        const response = await sendAsyncMessage('mail_price', { recipient: peerId });
        const data = response.data || {};
        chatPrice.textContent = t('mail.cost_value', { cost: data.cost != null ? data.cost : '—' });
        chatPrice.hidden = false;
    } catch (err) {
        chatPrice.hidden = true;
    }
}

async function openChat(chat) {
    activeConversation = chat.conversation_id;
    activePeer = chat.peer_id;
    ctrl.setTitle(chat.kind === 'system' ? t('mail.system_name') : (chat.peer_name || t('mail.unknown')));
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
        msgsEl.replaceChildren(el('p', 'mail-empty', t('mail.history_failed')));
    }
}

function stopCooldown() {
    if (cooldownTicker) {
        clearInterval(cooldownTicker);
        cooldownTicker = null;
    }
    if (sendBtn) {
        sendBtn.disabled = false;
        sendBtn.textContent = t('mail.send');
    }
    if (composeSend) {
        composeSend.disabled = false;
        composeSend.textContent = t('mail.send');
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
    return String(err?.message || '') === t('mail.cooldown');
}

async function sendCurrent() {
    const body = inputEl.value.trim();
    if (!body || cooldownUntil > Date.now()) return;
    let recipient = activePeer;
    if (recipient == null) recipient = ctrl.getTitle();
    try {
        await sendAsyncMessage('mail_send', { recipient, body });
        inputEl.value = '';
        startCooldown();
        openChat({ conversation_id: activeConversation, kind: 'direct', peer_name: ctrl.getTitle() });
    } catch (err) {
        if (isCooldownError(err)) startCooldown();
        showNotification(String(err?.message || t('mail.send_failed')), 'error');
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
        composePrice.textContent = t('mail.cost_value', { cost: data.cost != null ? data.cost : '—' });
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
        frag.appendChild(el('p', 'mail-results-note', t('mail.not_found')));
    }
    for (let i = 0; i < users.length; i++) {
        const user = users[i];
        const row = el('button', 'mail-result-row');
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
        resultsEl.replaceChildren(el('p', 'mail-results-note', t('mail.search_failed')));
        resultsEl.hidden = false;
    }
}

function showScreen(screen) {
    ctrl.showScreen(screen);
}

function showCompose() {
    composeTo.value = '';
    composeBody.value = '';
    composePrice.textContent = '';
    hideComposeResults();
    ctrl.setTitle(t('mail.compose'));
    showScreen(composeScreen);
    composeTo.focus({ preventScroll: true });
}

function goBack() {
    if (!chatScreen.hidden) {
        ctrl.setTitle(t('mail.title'));
        showScreen(listScreen);
        loadList();
    } else if (!composeScreen.hidden) {
        ctrl.setTitle(t('mail.title'));
        showScreen(listScreen);
    }
}

function close() {
    if (ctrl) ctrl.close();
}

function handleEscape() {
    if (!chatScreen.hidden || !composeScreen.hidden) goBack();
    else close();
}

function envelopeGlyph() {
    return [
        svgEl('rect', { x: 4.5, y: 7, width: 17, height: 9, rx: 1, fill: 'none', stroke: '#e8e8e8' }),
        svgEl('path', { d: 'M5.5 8l7.5 4.5L20.5 8', fill: 'none', stroke: '#e8e8e8', 'stroke-width': 1.2 })
    ];
}

function open() {
    if (ctrl || !document.body) return;

    ctrl = createPanel({
        width: 360,
        title: t('mail.title'),
        id: 'mail-title',
        backHandler: goBack,
        onEscape: handleEscape,
        glyph: envelopeGlyph,
        onClose: () => {
            stopCooldown();
            activeConversation = null;
            activePeer = null;
            ctrl = null;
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
            searchBtn = null;
            resultsEl = null;
            composeBody = null;
            composePrice = null;
            composeSend = null;
        }
    });
    const panel = ctrl.panel;

    listScreen = el('div', 'panel-screen mail-screen');
    const composeBtn = el('button', 'mail-compose-btn', t('mail.compose'));
    composeBtn.type = 'button';
    composeBtn.addEventListener('click', showCompose);
    listScreen.appendChild(composeBtn);
    listEl = el('div', 'mail-list');
    listScreen.appendChild(listEl);

    chatScreen = el('div', 'panel-screen mail-screen');
    msgsEl = el('div', 'mail-msgs');
    chatScreen.appendChild(msgsEl);
    chatPrice = el('div', 'mail-price');
    chatPrice.hidden = true;
    chatScreen.appendChild(chatPrice);
    inputWrap = el('div', 'mail-input-wrap');
    inputEl = el('input', 'mail-input');
    inputEl.type = 'text';
    inputEl.maxLength = 1000;
    inputEl.placeholder = t('mail.body');
    inputEl.addEventListener('keydown', e => { if (e.key === 'Enter') sendCurrent(); });
    sendBtn = el('button', 'mail-send-btn', t('mail.send'));
    sendBtn.type = 'button';
    sendBtn.addEventListener('click', sendCurrent);
    inputWrap.appendChild(inputEl);
    inputWrap.appendChild(sendBtn);
    chatScreen.appendChild(inputWrap);

    composeScreen = el('div', 'panel-screen mail-screen');
    const searchRow = el('div', 'mail-search-row');
    composeTo = el('input', 'mail-input');
    composeTo.type = 'text';
    composeTo.maxLength = 64;
    composeTo.placeholder = t('mail.to');
    composeTo.addEventListener('input', hideComposeResults);
    composeTo.addEventListener('keydown', e => {
        if (e.key === 'Enter') {
            e.preventDefault();
            runComposeSearch();
        }
    });
    searchBtn = el('button', 'mail-search-btn', t('mail.search'));
    searchBtn.type = 'button';
    searchBtn.addEventListener('click', runComposeSearch);
    searchRow.appendChild(composeTo);
    searchRow.appendChild(searchBtn);
    composeScreen.appendChild(searchRow);
    resultsEl = el('div', 'mail-results');
    resultsEl.hidden = true;
    composeScreen.appendChild(resultsEl);
    composePrice = el('div', 'mail-price');
    composeBody = el('textarea', 'mail-textarea');
    composeBody.maxLength = 1000;
    composeBody.placeholder = t('mail.body');
    composeSend = el('button', 'mail-send-btn', t('mail.send'));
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
            showNotification(String(err?.message || t('mail.send_failed')), 'error');
        }
    });
    composeScreen.appendChild(composeTo);
    composeScreen.appendChild(composePrice);
    composeScreen.appendChild(composeBody);
    composeScreen.appendChild(composeSend);

    ctrl.addScreen(listScreen);
    ctrl.addScreen(chatScreen);
    ctrl.addScreen(composeScreen);
    ctrl.focus(ctrl.closeButton);
    ctrl.open();

    ctrl.showScreen(listScreen);
    loadList();
    resumeCooldown();
}

export function openMail() {
    open();
}

export function onMailNew(push) {
    const conversationId = push && typeof push.conversation_id === 'number' ? push.conversation_id : null;
    if (conversationId == null) return;

    if (ctrl && !chatScreen.hidden && activeConversation === conversationId) {
        openChat({ conversation_id: conversationId, kind: push.kind, peer_name: ctrl.getTitle() });
        return;
    }

    if (ctrl) {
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