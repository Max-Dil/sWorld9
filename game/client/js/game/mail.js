// client/js/game/mail.js
import { sendAsyncMessage } from '/js/game/websockets.js';
import { showNotification } from '/js/game/notifications.js';
import { createPanel, el, svgEl, t } from '/js/game/panels.js';
import { playSfx, playStinger } from '/js/game/audio.js';

const SEND_COOLDOWN_MS = 3000;
const PAGE_LIMIT = 100;
const BOTTOM_GAP = 120;
const DAY_MS = 86400000;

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
let earlierBtn = null;
let newBtn = null;
let composeTo = null;
let searchBtn = null;
let resultsEl = null;
let composeBody = null;
let composePrice = null;
let composeSend = null;
let activeConversation = null;
let activeKind = null;
let activeClanMember = false;
let activePeer = null;
let activePage = 1;
let totalPages = 1;
let loadingEarlier = false;
let lastDay = null;
let msgIds = new Set();
let myId = null;
let myIdRequest = null;
let unreadTotal = 0;
let cooldownUntil = 0;
let cooldownTicker = null;
const dayFormats = new Map();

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

function setEnabled(elm, enabled) {
    if (elm) elm.disabled = !enabled;
}

function playChatSound(kind) {
    if (kind === 'attack') playStinger('stg_battle_hit');
    else if (kind === 'revolt') playStinger('stg_revolt');
    else if (kind === 'pact') playStinger('stg_claim');
    else if (kind === 'clan') playSfx('sfx_msg_in');
}

function updateClanInput() {
    if (activeKind !== 'clan') return;
    const allowed = activeClanMember;
    setEnabled(inputEl, allowed);
    setEnabled(sendBtn, allowed);
    if (inputEl) inputEl.placeholder = allowed ? t('mail.body') : t('mail.clan_readonly');
}

function chatPreview(chat) {
    if (chat.last_kind === 'attack') {
        return t('mail.attack_preview', { name: chat.peer_name || '' });
    }
    if (chat.last_kind === 'revolt') {
        return t('mail.revolt_preview', { name: chat.last_from_name || chat.peer_name || '' });
    }
    if (chat.last_kind === 'pact') {
        return t('mail.pact_preview', { name: chat.last_from_name || chat.peer_name || '' });
    }
    if (chat.last_kind === 'clan') {
        return t('mail.clan_preview', { name: chat.last_from_name || '' }) + (chat.last_body ? ': ' + chat.last_body : '');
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
        listEl.appendChild(el('p', 'mail-empty', t('mail.empty')));
        return;
    }

    const frag = document.createDocumentFragment();
    for (let i = 0; i < chats.length; i++) {
        const chat = chats[i];
        const row = el('button', 'mail-chat-row');
        row.type = 'button';

        const head = el('div', 'mail-chat-head');
        const nameRow = el('div', 'mail-chat-name-row');
        nameRow.appendChild(el('span', 'mail-chat-name',
            chat.kind === 'system' ? t('mail.system_name') : (chat.peer_name || t('mail.unknown'))));
        if (chat.kind === 'clan') nameRow.appendChild(el('span', 'mail-clan-badge', t('mail.clan_badge')));
        head.appendChild(nameRow);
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

function formatTime(ts) {
    if (typeof ts !== 'number' || ts <= 0) return '';
    const d = new Date(ts * 1000);
    return String(d.getHours()).padStart(2, '0') + ':' + String(d.getMinutes()).padStart(2, '0');
}

function dayKey(ts) {
    const d = new Date(ts * 1000);
    return d.getFullYear() + '-' + d.getMonth() + '-' + d.getDate();
}

function dayFormatter(withYear) {
    const key = withYear ? 'y' : 'n';
    let f = dayFormats.get(key);
    if (!f) {
        const locale = window.i18n && window.i18n.lang === 'ru' ? 'ru-RU' : 'en-US';
        const options = { day: 'numeric', month: 'long' };
        if (withYear) options.year = 'numeric';
        f = new Intl.DateTimeFormat(locale, options);
        dayFormats.set(key, f);
    }
    return f;
}

function dayLabel(ts) {
    const d = new Date(ts * 1000);
    const now = new Date();
    const today = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
    const that = new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
    if (that === today) return t('mail.day_today');
    if (today - that === DAY_MS) return t('mail.day_yesterday');
    return dayFormatter(d.getFullYear() !== now.getFullYear()).format(d);
}

function ensureMyId() {
    if (myId != null || myIdRequest) return;
    myIdRequest = sendAsyncMessage('user_get_data');
    myIdRequest.then(response => {
        const user = response.data;
        if (user && typeof user.id === 'number') myId = user.id;
        myIdRequest = null;
    }).catch(() => {
        myIdRequest = null;
    });
}

function isOwnMessage(msg) {
    return msg.sender_id != null && msg.sender_id === myId;
}

function isNearBottom() {
    if (!msgsEl) return true;
    return msgsEl.scrollHeight - msgsEl.scrollTop - msgsEl.clientHeight < BOTTOM_GAP;
}

function scrollToBottom() {
    if (!msgsEl) return;
    msgsEl.scrollTop = msgsEl.scrollHeight;
}

function updateNewPill() {
    if (newBtn) newBtn.hidden = isNearBottom();
}

function handleMsgsScroll() {
    updateNewPill();
}

function renderMessage(msg) {
    const wrap = el('div', 'mail-msg');

    if (msg.kind === 'clan') {
        if (isOwnMessage(msg)) {
            wrap.classList.add('mail-msg-own');
        } else {
            wrap.classList.add('mail-msg-other');
            wrap.appendChild(el('div', 'mail-msg-sender', msg.from_name || t('mail.unknown')));
        }
        wrap.appendChild(el('div', 'mail-msg-body', msg.body || ''));
        wrap.appendChild(el('div', 'mail-msg-time', formatTime(msg.created_at)));
        return wrap;
    }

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
        wrap.appendChild(el('div', 'mail-msg-time', formatTime(msg.created_at)));
        return wrap;
    }

    if (msg.kind === 'revolt') {
        let info = null;
        if (msg.data) {
            try { info = JSON.parse(msg.data); } catch (e) { info = null; }
        }
        const name = msg.from_name || '';
        const body = info && typeof info.x === 'number' && typeof info.y === 'number'
            ? t('mail.revolt_message', { name, x: info.x, y: info.y })
            : t('mail.revolt_short', { name });
        wrap.classList.add('mail-msg-attack');
        wrap.appendChild(el('div', 'mail-msg-body', body));
        wrap.appendChild(el('div', 'mail-msg-time', formatTime(msg.created_at)));
        return wrap;
    }

    if (msg.kind === 'pact') {
        let info = null;
        if (msg.data) {
            try { info = JSON.parse(msg.data); } catch (e) { info = null; }
        }
        const name = msg.from_name || '';
        const type = info && info.type;
        const body = type === 'accepted'
            ? t('mail.pact_accepted', { name, days: info.days })
            : type === 'ended'
                ? t('mail.pact_ended', { name })
                : t('mail.pact_request', { name, days: info && info.days });
        wrap.classList.add('mail-msg-attack');
        wrap.appendChild(el('div', 'mail-msg-body', body));
        wrap.appendChild(el('div', 'mail-msg-time', formatTime(msg.created_at)));
        return wrap;
    }

    if (msg.kind !== 'message') {
        if (msg.subject) wrap.appendChild(el('div', 'mail-msg-subject', msg.subject));
        wrap.appendChild(el('div', 'mail-msg-sender', msg.from_name || t('mail.system_name')));
        wrap.appendChild(el('div', 'mail-msg-body', msg.body || ''));
        wrap.appendChild(el('div', 'mail-msg-time', formatTime(msg.created_at)));
        return wrap;
    }

    if (isOwnMessage(msg)) {
        wrap.classList.add('mail-msg-own');
    } else {
        wrap.classList.add('mail-msg-other');
        wrap.appendChild(el('div', 'mail-msg-sender', msg.from_name || t('mail.unknown')));
    }
    wrap.appendChild(el('div', 'mail-msg-body', msg.body || ''));
    wrap.appendChild(el('div', 'mail-msg-time', formatTime(msg.created_at)));
    return wrap;
}

function buildDaySeparator(ts) {
    const sep = el('div', 'mail-day', dayLabel(ts));
    sep.dataset.day = dayKey(ts);
    return sep;
}

function appendMessageNode(msg) {
    if (!msgsEl) return;
    if (typeof msg.id === 'number' && msgIds.has(msg.id)) return;
    const ts = typeof msg.created_at === 'number' && msg.created_at > 0
        ? msg.created_at
        : Math.floor(Date.now() / 1000);
    const key = dayKey(ts);
    if (key !== lastDay) {
        msgsEl.appendChild(buildDaySeparator(ts));
        lastDay = key;
    }
    if (typeof msg.id === 'number') msgIds.add(msg.id);
    msgsEl.appendChild(renderMessage(msg));
}

function renderMessages(messages) {
    msgsEl.replaceChildren();
    msgIds = new Set();
    lastDay = null;
    const frag = document.createDocumentFragment();
    for (let i = 0; i < messages.length; i++) {
        const msg = messages[i];
        const ts = typeof msg.created_at === 'number' && msg.created_at > 0 ? msg.created_at : 0;
        const key = dayKey(ts);
        if (key !== lastDay) {
            frag.appendChild(buildDaySeparator(ts));
            lastDay = key;
        }
        if (typeof msg.id === 'number') msgIds.add(msg.id);
        frag.appendChild(renderMessage(msg));
    }
    msgsEl.appendChild(frag);
    scrollToBottom();
}

function firstMessageNode() {
    const children = msgsEl.children;
    for (let i = 0; i < children.length; i++) {
        if (children[i].classList.contains('mail-msg')) return children[i];
    }
    return null;
}

function precedingSeparator(node) {
    let cur = node.previousElementSibling;
    while (cur) {
        if (cur.classList.contains('mail-day')) return cur;
        cur = cur.previousElementSibling;
    }
    return null;
}

function prependMessages(messagesDesc) {
    if (!msgsEl || messagesDesc.length === 0) return;
    const oldFirst = firstMessageNode();
    if (!oldFirst) {
        renderMessages(messagesDesc.slice().reverse());
        return;
    }
    const oldSep = precedingSeparator(oldFirst);
    const prevHeight = msgsEl.scrollHeight;
    const prevTop = msgsEl.scrollTop;

    const frag = document.createDocumentFragment();
    let prevKey = null;
    for (let i = messagesDesc.length - 1; i >= 0; i--) {
        const msg = messagesDesc[i];
        const ts = typeof msg.created_at === 'number' && msg.created_at > 0 ? msg.created_at : 0;
        const key = dayKey(ts);
        if (key !== prevKey) {
            frag.appendChild(buildDaySeparator(ts));
            prevKey = key;
        }
        if (typeof msg.id === 'number') msgIds.add(msg.id);
        frag.appendChild(renderMessage(msg));
    }
    msgsEl.insertBefore(frag, oldSep || oldFirst);
    if (oldSep && prevKey === oldSep.dataset.day) oldSep.remove();
    msgsEl.scrollTop = prevTop + (msgsEl.scrollHeight - prevHeight);
}

function updateEarlierBtn() {
    if (earlierBtn) earlierBtn.hidden = activePage >= totalPages;
}

async function loadEarlier() {
    if (loadingEarlier || activePage >= totalPages || !activeConversation) return;
    loadingEarlier = true;
    earlierBtn.disabled = true;
    try {
        const response = await sendAsyncMessage('mail_history', {
            conversation_id: activeConversation,
            page: activePage + 1,
            limit: PAGE_LIMIT
        });
        const data = response.data || {};
        const messages = Array.isArray(data.messages) ? data.messages : [];
        if (typeof data.page === 'number') activePage = data.page;
        if (typeof data.pages === 'number') totalPages = data.pages;
        prependMessages(messages);
        updateEarlierBtn();
    } catch (err) {
        showNotification(String(err?.message || t('mail.history_failed')), 'error');
    }
    loadingEarlier = false;
    earlierBtn.disabled = false;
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
        const cost = response.data;
        chatPrice.textContent = t('mail.cost_value', { cost: cost != null ? cost : '—' });
        chatPrice.hidden = false;
    } catch (err) {
        chatPrice.hidden = true;
    }
}

async function openChat(chat) {
    activeConversation = chat.conversation_id;
    activeKind = chat.kind || 'direct';
    activeClanMember = chat.clan_member === true;
    activePeer = chat.peer_id;
    activePage = 1;
    totalPages = 1;
    if (myIdRequest) {
        try { await myIdRequest; } catch (e) { }
    }
    ctrl.setTitle(chat.kind === 'system' ? t('mail.system_name') : (chat.peer_name || t('mail.unknown')));
    playChatSound(chat.kind);
    showScreen(chatScreen);
    inputWrap.hidden = chat.kind === 'system';
    updateClanInput();
    chatPrice.hidden = true;
    msgsEl.replaceChildren();
    msgIds = new Set();
    lastDay = null;
    updateEarlierBtn();
    newBtn.hidden = true;

    try {
        const response = await sendAsyncMessage('mail_history', {
            conversation_id: chat.conversation_id,
            page: 1,
            limit: PAGE_LIMIT
        });
        const data = response.data || {};
        activePeer = data.peer_id != null ? data.peer_id : activePeer;
        if (typeof data.clan_member === 'boolean') activeClanMember = data.clan_member;
        totalPages = typeof data.pages === 'number' ? data.pages : 1;
        updateClanInput();
        updateEarlierBtn();
        renderMessages((data.messages || []).slice().reverse());
        updateNewPill();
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
    if (activeKind === 'clan') {
        if (!activeClanMember) {
            showNotification(t('mail.clan_readonly'), 'error');
            return;
        }
        try {
            const response = await sendAsyncMessage('clans_chat_send', { message: body });
            const data = response.data || {};
            inputEl.value = '';
            startCooldown();
            appendMessageNode({
                id: data.message_id,
                sender_id: myId,
                from_name: null,
                kind: 'clan',
                subject: null,
                body: body,
                data: null,
                created_at: typeof data.created_at === 'number' ? data.created_at : Math.floor(Date.now() / 1000)
            });
            scrollToBottom();
            updateNewPill();
            playSfx('sfx_msg_out');
            loadList();
        } catch (err) {
            if (String(err?.message || '') === t('clans.chat_cooldown')) startCooldown();
            showNotification(String(err?.message || t('mail.send_failed')), 'error');
        }
        return;
    }
    let recipient = activePeer;
    if (recipient == null) recipient = ctrl.getTitle();
    try {
        const response = await sendAsyncMessage('mail_send', { recipient, body });
        const data = response.data || {};
        inputEl.value = '';
        startCooldown();
        appendMessageNode({
            id: data.message_id,
            sender_id: myId,
            from_name: null,
            kind: 'message',
            subject: null,
            body: body,
            data: null,
            created_at: typeof data.created_at === 'number' ? data.created_at : Math.floor(Date.now() / 1000)
        });
        scrollToBottom();
        updateNewPill();
        playSfx('sfx_msg_out');
        loadList();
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
        const cost = response.data;
        composePrice.textContent = t('mail.cost_value', { cost: cost != null ? cost : '—' });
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

    ensureMyId();

    ctrl = createPanel({
        width: 360,
        title: t('mail.title'),
        id: 'mail-title',
        scene: 'mail',
        backHandler: goBack,
        onEscape: handleEscape,
        glyph: envelopeGlyph,
        onClose: () => {
            stopCooldown();
            activeConversation = null;
            activeKind = null;
            activeClanMember = false;
            activePeer = null;
            activePage = 1;
            totalPages = 1;
            loadingEarlier = false;
            lastDay = null;
            msgIds = new Set();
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
            earlierBtn = null;
            newBtn = null;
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
    earlierBtn = el('button', 'mail-earlier', t('mail.earlier'));
    earlierBtn.type = 'button';
    earlierBtn.hidden = true;
    earlierBtn.addEventListener('click', loadEarlier);
    chatScreen.appendChild(earlierBtn);
    msgsEl = el('div', 'mail-msgs');
    msgsEl.addEventListener('scroll', handleMsgsScroll, { passive: true });
    chatScreen.appendChild(msgsEl);
    newBtn = el('button', 'mail-new-pill', '↓ ' + t('mail.new_below'));
    newBtn.type = 'button';
    newBtn.hidden = true;
    newBtn.addEventListener('click', scrollToBottom);
    chatScreen.appendChild(newBtn);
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

export function openMailTo(peerId, peerName) {
    if (typeof peerId !== 'number') return;
    if (!ctrl) open();
    if (!ctrl) return;
    composeTo.value = typeof peerName === 'string' ? peerName : '';
    composeBody.value = '';
    composePrice.textContent = '';
    hideComposeResults();
    loadComposePrice(peerId);
    ctrl.setTitle(t('mail.compose'));
    showScreen(composeScreen);
    composeTo.focus({ preventScroll: true });
}

export function openMailChat(conversationId, peerName) {
    if (typeof conversationId !== 'number') return;
    if (!ctrl) open();
    if (!ctrl) return;
    openChat({
        conversation_id: conversationId,
        kind: 'clan',
        peer_name: peerName || ''
    });
}

export function onMailNew(push) {
    const conversationId = push && typeof push.conversation_id === 'number' ? push.conversation_id : null;
    if (conversationId == null) return;

    const chatOpen = ctrl && !chatScreen.hidden && activeConversation === conversationId;
    const messageKind = push.message_kind || push.kind || 'message';

    if (chatOpen && typeof push.id === 'number') {
        const wasNear = isNearBottom();
        appendMessageNode({
            id: push.id,
            sender_id: push.sender_id,
            from_name: push.from_name,
            kind: messageKind,
            subject: push.subject,
            body: push.body,
            data: push.data,
            created_at: push.created_at
        });
        if (wasNear) scrollToBottom();
        updateNewPill();
        if (typeof push.sender_id === 'number' && push.sender_id !== myId) playChatSound(messageKind);
        sendAsyncMessage('mail_read', { conversation_id: conversationId }).catch(() => { });
        loadList();
        return;
    }

    if (chatOpen) {
        openChat({ conversation_id: conversationId, kind: push.kind, peer_name: ctrl.getTitle() });
        return;
    }

    if (ctrl) {
        playSfx('sfx_mail_new');
        loadList();
        return;
    }

    playSfx('sfx_mail_new');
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