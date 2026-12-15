// client/js/game/mail.js
import { sendAsyncMessage } from '/js/game/websockets.js';
import { showNotification } from '/js/game/notifications.js';
import { createPanel, el, svgEl, t } from '/js/game/panels.js';
import { playSfx, playStinger } from '/js/game/audio.js';
import { dialogs } from '/js/game/dialogs.js';
import {
    getModelName,
    contextLimit,
    openModelPicker,
    isPickerVisible,
    pickerBack,
    buildAiHeader,
    resetPicker
} from '/js/game/ai.js';

const SEND_COOLDOWN_MS = 3000;
const PAGE_LIMIT = 100;
const BOTTOM_GAP = 120;
const DAY_MS = 86400000;
const AI_MAX_MESSAGE = 4000;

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
let msgNodes = new Map();
let toolbar = null;
let aiHeader = null;
let deleteBtn = null;
let stream = null;
let activeAi = null;
let editingMsg = null;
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
    else if (kind === 'clan' || kind === 'ai') playSfx('sfx_msg_in');
}

function updateClanInput() {
    if (activeKind !== 'clan') return;
    const allowed = activeClanMember;
    setEnabled(inputEl, allowed);
    setEnabled(sendBtn, allowed);
    if (inputEl) inputEl.placeholder = allowed ? t('mail.body') : t('mail.clan_readonly');
}

function aiErrorText(code) {
    const base = t('ai.error');
    if (typeof code !== 'string' || code === '') return base;
    let detail = t(code);
    if (detail === code) {
        if (code.slice(0, 3) === 'ai.' || /^[a-z]+\.[a-z_]+$/.test(code)) return base;
        detail = code;
    }
    if (detail.length > 160) detail = detail.slice(0, 157) + '…';
    return base + ': ' + detail;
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

        const chatName = chat.kind === 'system'
            ? t('mail.system_name')
            : chat.kind === 'ai'
                ? 'AI · ' + getModelName(chat.model_id)
                : (chat.peer_name || t('mail.unknown'));

        const head = el('div', 'mail-chat-head');
        const nameRow = el('div', 'mail-chat-name-row');
        nameRow.appendChild(el('span', 'mail-chat-name', chatName));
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

function registerMsgNode(msg, node, bodyEl) {
    if (typeof msg.id !== 'number') return;
    msgNodes.set(msg.id, { msg, node, bodyEl });
}

function parseMsgData(msg) {
    if (!msg.data) return null;
    try { return JSON.parse(msg.data); } catch (e) { return null; }
}

function editedMark(msg) {
    const info = parseMsgData(msg);
    return info && info.edited ? el('div', 'mail-msg-edited', t('mail.edited')) : null;
}

function buildEditButton(msg) {
    const btn = el('button', 'mail-msg-edit-btn', '✎');
    btn.type = 'button';
    btn.setAttribute('aria-label', t('mail.edit'));
    btn.addEventListener('click', () => startEdit(msg));
    return btn;
}

const MD_SPLIT = /(\*\*[^*]+\*\*|\*[^*\s][^*]*\*|`[^`]+`)/g;

function renderFormattedBody(text) {
    const frag = document.createDocumentFragment();
    const parts = String(text).split(MD_SPLIT);
    for (let i = 0; i < parts.length; i++) {
        const part = parts[i];
        if (!part) continue;
        const len = part.length;
        if (len > 4 && part.slice(0, 2) === '**' && part.slice(-2) === '**') {
            frag.appendChild(el('span', 'mail-md-b', part.slice(2, -2)));
        } else if (len > 2 && part[0] === '*' && part[len - 1] === '*') {
            frag.appendChild(el('span', 'mail-md-i', part.slice(1, -1)));
        } else if (len > 2 && part[0] === '`' && part[len - 1] === '`') {
            frag.appendChild(el('span', 'mail-md-code', part.slice(1, -1)));
        } else {
            frag.appendChild(document.createTextNode(part));
        }
    }
    return frag;
}

function renderMessage(msg) {
    const wrap = el('div', 'mail-msg');

    if (msg.kind === 'ai') {
        const info = parseMsgData(msg);
        const own = msg.sender_id != null && msg.sender_id === myId;
        if (own) {
            wrap.classList.add('mail-msg-own');
        } else {
            wrap.classList.add('mail-msg-other');
            wrap.appendChild(el('div', 'mail-msg-sender', msg.from_name || 'AI'));
            if (info && info.limit) wrap.classList.add('ai-msg-limit');
        }
        const bodyEl = el('div', 'mail-msg-body');
        if (info && info.limit) {
            bodyEl.textContent = t(info.limit_type === 'ip' ? 'ai.limit_reached_ip' : 'ai.limit_reached');
        } else {
            bodyEl.appendChild(renderFormattedBody(msg.body || ''));
        }
        wrap.appendChild(bodyEl);
        if (own) wrap.appendChild(buildEditButton(msg));
        if (info && info.cancelled) wrap.appendChild(el('div', 'ai-msg-cancelled', t('ai.cancelled_mark')));
        wrap.appendChild(el('div', 'mail-msg-time', formatTime(msg.created_at)));
        registerMsgNode(msg, wrap, bodyEl);
        return wrap;
    }

    if (msg.kind === 'clan') {
        const bodyEl = el('div', 'mail-msg-body', msg.body || '');
        const own = isOwnMessage(msg);
        if (own) {
            wrap.classList.add('mail-msg-own');
        } else {
            wrap.classList.add('mail-msg-other');
            wrap.appendChild(el('div', 'mail-msg-sender', msg.from_name || t('mail.unknown')));
        }
        wrap.appendChild(bodyEl);
        if (own) wrap.appendChild(buildEditButton(msg));
        const mark = editedMark(msg);
        if (mark) wrap.appendChild(mark);
        wrap.appendChild(el('div', 'mail-msg-time', formatTime(msg.created_at)));
        registerMsgNode(msg, wrap, bodyEl);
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

    const bodyEl = el('div', 'mail-msg-body', msg.body || '');
    const own = isOwnMessage(msg);
    if (own) {
        wrap.classList.add('mail-msg-own');
    } else {
        wrap.classList.add('mail-msg-other');
        wrap.appendChild(el('div', 'mail-msg-sender', msg.from_name || t('mail.unknown')));
    }
    wrap.appendChild(bodyEl);
    if (own) wrap.appendChild(buildEditButton(msg));
    const mark = editedMark(msg);
    if (mark) wrap.appendChild(mark);
    wrap.appendChild(el('div', 'mail-msg-time', formatTime(msg.created_at)));
    registerMsgNode(msg, wrap, bodyEl);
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
    msgNodes = new Map();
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
        console.error('[game/client/js/game/mail.js] Error:', err);
        showNotification(String(err?.message || t('mail.history_failed')), 'error');
    }
    loadingEarlier = false;
    earlierBtn.disabled = false;
}

async function loadList() {
    if (!listEl) return;
    try {
        const response = await sendAsyncMessage('mail_list', { page: 1, limit: 100 });
        renderList(response.data || { chats: [], unread_total: 0 });
    } catch (err) {
        console.error('[game/client/js/game/mail.js] Error:', err);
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
        console.error('[game/client/js/game/mail.js] Error:', err);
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
    if (editingMsg) cancelEdit();
    if (chat.kind === 'ai') {
        activeAi = {
            model_id: chat.model_id,
            include_userdata: chat.include_userdata !== false,
            spent: typeof chat.spent === 'number' ? chat.spent : 0,
            context_bytes: 0,
            context_limit: typeof chat.context_limit === 'number' ? chat.context_limit : contextLimit(),
            usage_bytes: 0,
            usage_limit: 0
        };
        ctrl.setTitle(aiChatTitle(chat.model_id));
    } else {
        activeAi = null;
        ctrl.setTitle(chat.kind === 'system' ? t('mail.system_name') : (chat.peer_name || t('mail.unknown')));
    }
    playChatSound(chat.kind);
    showScreen(chatScreen);
    inputWrap.hidden = chat.kind === 'system';
    inputEl.maxLength = chat.kind === 'ai' ? AI_MAX_MESSAGE : 1000;
    updateClanInput();
    chatPrice.hidden = true;
    if (toolbar) {
        toolbar.hidden = false;
        if (aiHeader) aiHeader.root.hidden = activeKind !== 'ai';
        if (deleteBtn) deleteBtn.hidden = activeKind === 'clan';
    }
    msgsEl.replaceChildren();
    msgIds = new Set();
    msgNodes = new Map();
    lastDay = null;
    updateEarlierBtn();
    updateSendButton();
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
        if (activeAi && typeof data.model_id === 'number') {
            activeAi.model_id = data.model_id;
            if (typeof data.include_userdata === 'boolean') activeAi.include_userdata = data.include_userdata;
            if (typeof data.spent === 'number') activeAi.spent = data.spent;
            if (typeof data.context_bytes === 'number') activeAi.context_bytes = data.context_bytes;
            if (typeof data.context_limit === 'number') activeAi.context_limit = data.context_limit;
            if (typeof data.usage_bytes === 'number') activeAi.usage_bytes = data.usage_bytes;
            if (typeof data.usage_limit === 'number') activeAi.usage_limit = data.usage_limit;
            if (aiHeader) aiHeader.update(activeAi);
            ctrl.setTitle(aiChatTitle(activeAi.model_id));
        }
        totalPages = typeof data.pages === 'number' ? data.pages : 1;
        updateClanInput();
        updateEarlierBtn();
        renderMessages((data.messages || []).slice().reverse());
        reattachStream();
        updateNewPill();
        sendAsyncMessage('mail_read', { conversation_id: chat.conversation_id }).catch(() => { });
        loadList();
        if (!inputWrap.hidden && activeKind !== 'ai') loadChatPrice(activePeer);
    } catch (err) {
        console.error('[game/client/js/game/mail.js] Error:', err);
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

function aiActiveModelName() {
    return activeAi ? getModelName(activeAi.model_id) : 'AI';
}

function aiChatTitle(modelId) {
    return 'AI · ' + getModelName(modelId);
}

function updateSendButton() {
    if (!sendBtn) return;
    if (stream && stream.conversation_id === activeConversation) {
        sendBtn.textContent = t('ai.cancel');
        sendBtn.classList.add('mail-send-btn-cancel');
    } else {
        sendBtn.textContent = t('mail.send');
        sendBtn.classList.remove('mail-send-btn-cancel');
    }
}

function removeMessagesAfter(messageId) {
    for (const [id, entry] of msgNodes) {
        if (id > messageId) {
            entry.node.remove();
            msgNodes.delete(id);
            msgIds.delete(id);
        }
    }
}

function buildTypingBody() {
    const bodyEl = el('div', 'mail-msg-body ai-typing');
    bodyEl.appendChild(el('span', null, t('ai.working')));
    bodyEl.appendChild(el('span', 'ai-dot'));
    bodyEl.appendChild(el('span', 'ai-dot'));
    bodyEl.appendChild(el('span', 'ai-dot'));
    return bodyEl;
}

function startStream(requestId) {
    if (!msgsEl || requestId == null) return;
    stream = {
        request_id: requestId,
        conversation_id: activeConversation,
        node: null,
        bodyEl: null,
        text: ''
    };
    const wrap = el('div', 'mail-msg mail-msg-other ai-msg-streaming');
    wrap.appendChild(el('div', 'mail-msg-sender', aiActiveModelName()));
    const bodyEl = buildTypingBody();
    wrap.appendChild(bodyEl);
    stream.node = wrap;
    stream.bodyEl = bodyEl;
    msgsEl.appendChild(wrap);
    scrollToBottom();
    updateSendButton();
}

function reattachStream() {
    if (!stream || stream.conversation_id !== activeConversation || !msgsEl) return;
    const wrap = el('div', 'mail-msg mail-msg-other ai-msg-streaming');
    wrap.appendChild(el('div', 'mail-msg-sender', aiActiveModelName()));
    const bodyEl = buildTypingBody();
    wrap.appendChild(bodyEl);
    stream.node = wrap;
    stream.bodyEl = bodyEl;
    msgsEl.appendChild(wrap);
    scrollToBottom();
}

function cancelEdit() {
    if (!editingMsg) return;
    const entry = msgNodes.get(editingMsg.id);
    if (entry) {
        const fresh = renderMessage(entry.msg);
        entry.node.replaceWith(fresh);
    }
    editingMsg = null;
}

function startEdit(msg) {
    if (editingMsg) cancelEdit();
    const entry = msgNodes.get(msg.id);
    if (!entry) return;
    editingMsg = { id: msg.id, node: entry.node };
    const editor = el('div', 'mail-edit-wrap');
    const textarea = el('textarea', 'mail-textarea mail-edit-textarea');
    textarea.maxLength = activeKind === 'ai' ? AI_MAX_MESSAGE : 1000;
    textarea.value = entry.bodyEl.textContent;
    const actions = el('div', 'mail-edit-actions');
    const saveBtn = el('button', 'mail-edit-save', t('mail.save'));
    saveBtn.type = 'button';
    const cancelBtn = el('button', 'mail-edit-cancel', t('mail.cancel'));
    cancelBtn.type = 'button';
    saveBtn.addEventListener('click', () => commitEdit(textarea.value));
    cancelBtn.addEventListener('click', cancelEdit);
    actions.appendChild(saveBtn);
    actions.appendChild(cancelBtn);
    editor.appendChild(textarea);
    editor.appendChild(actions);
    entry.node.replaceChildren(editor);
    textarea.focus({ preventScroll: true });
}

async function commitEdit(text) {
    if (!editingMsg) return;
    const id = editingMsg.id;
    const node = editingMsg.node;
    editingMsg = null;
    try {
        const response = await sendAsyncMessage('mail_edit', { message_id: id, body: text });
        const data = response.data || {};
        const entry = msgNodes.get(id);
        if (entry && entry.node === node) {
            entry.msg.body = text;
            if (activeKind !== 'ai') entry.msg.data = '{"edited":true}';
            const fresh = renderMessage(entry.msg);
            entry.node.replaceWith(fresh);
        }
        if (activeKind === 'ai') {
            removeMessagesAfter(id);
            if (typeof data === 'string') startStream(data);
            if (data && data.error) showNotification(aiErrorText(data.error), 'error');
        }
    } catch (err) {
        console.error('[game/client/js/game/mail.js] Error:', err);
        showNotification(String(err?.message || t('mail.edit_failed')), 'error');
        cancelEdit();
    }
}

async function deleteActiveChat() {
    if (!activeConversation) return;
    const confirmed = await dialogs.confirm({
        title: t('mail.delete_title'),
        message: t('mail.delete_confirm'),
        confirmText: t('mail.delete')
    });
    if (!confirmed || !activeConversation || !ctrl) return;
    try {
        await sendAsyncMessage('mail_delete', { conversation_id: activeConversation });
        activeConversation = null;
        activeKind = null;
        activeAi = null;
        ctrl.setTitle(t('mail.title'));
        showScreen(listScreen);
        loadList();
        showNotification(t('mail.deleted'), 'success');
    } catch (err) {
        console.error('[game/client/js/game/mail.js] Error:', err);
        showNotification(String(err?.message || t('mail.delete_failed')), 'error');
    }
}

async function toggleAiData(value) {
    try {
        await sendAsyncMessage('ai_settings', { conversation_id: activeConversation, include_userdata: value });
        if (activeAi) activeAi.include_userdata = value;
    } catch (err) {
        console.error('[game/client/js/game/mail.js] Error:', err);
        showNotification(String(err?.message || t('ai.settings_failed')), 'error');
        if (aiHeader && activeAi) aiHeader.update(activeAi);
    }
}

function openAiModelPicker() {
    openModelPicker(ctrl, listScreen, showScreen, activeAi ? activeAi.model_id : null, async (modelId) => {
        try {
            await sendAsyncMessage('ai_model', { conversation_id: activeConversation, model_id: modelId });
            if (activeAi) activeAi.model_id = modelId;
            if (aiHeader) aiHeader.update(activeAi);
            ctrl.setTitle(aiChatTitle(modelId));
            showScreen(chatScreen);
            loadList();
        } catch (err) {
            console.error('[game/client/js/game/mail.js] Error:', err);
            showNotification(String(err?.message || t('ai.model_failed')), 'error');
            showScreen(chatScreen);
        }
    });
}

async function createAiChat(modelId) {
    try {
        const response = await sendAsyncMessage('ai_create', { model_id: modelId });
        const data = response.data || {};
        pickerBack(listScreen, showScreen);
        openChat({
            conversation_id: data.conversation_id,
            kind: 'ai',
            model_id: data.model_id,
            include_userdata: data.include_userdata,
            spent: data.spent,
            context_limit: data.context_limit
        });
        loadList();
    } catch (err) {
        console.error('[game/client/js/game/mail.js] Error:', err);
        showNotification(String(err?.message || t('ai.create_failed')), 'error');
        pickerBack(listScreen, showScreen);
    }
}

async function sendCurrent() {
    if (activeKind === 'ai' && stream && stream.conversation_id === activeConversation) {
        try {
            await sendAsyncMessage('ai_cancel', { conversation_id: activeConversation });
        } catch (err) {
            console.error('[game/client/js/game/mail.js] Error:', err);
            showNotification(String(err?.message || t('ai.cancel_failed')), 'error');
        }
        if (stream && stream.node) stream.node.remove();
        stream = null;
        updateSendButton();
        return;
    }
    const body = inputEl.value.trim();
    if (!body || cooldownUntil > Date.now()) return;
    if (activeKind === 'ai') {
        if (body.length > AI_MAX_MESSAGE) {
            showNotification(t('ai.body_too_long'), 'error');
            return;
        }
        try {
            const response = await sendAsyncMessage('ai_send', { conversation_id: activeConversation, message: body });
            const data = response.data || {};
            inputEl.value = '';
            if (data === true) {
                loadList();
                return;
            }
            appendMessageNode({
                id: data.message_id,
                sender_id: myId,
                from_name: null,
                kind: 'ai',
                subject: null,
                body: body,
                data: null,
                created_at: typeof data.created_at === 'number' ? data.created_at : Math.floor(Date.now() / 1000)
            });
            scrollToBottom();
            updateNewPill();
            playSfx('sfx_msg_out');
            loadList();
            if (data.request_id != null) {
                startStream(data.request_id);
                if (aiHeader && activeAi && typeof data.context_bytes === 'number') {
                    activeAi.context_bytes = data.context_bytes;
                    aiHeader.update(activeAi);
                }
            } else if (data.error) {
                showNotification(aiErrorText(data.error), 'error');
            }
        } catch (err) {
            console.error('[game/client/js/game/mail.js] Error:', err);
            showNotification(String(err?.message || t('ai.send_failed')), 'error');
        }
        return;
    }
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
            console.error('[game/client/js/game/mail.js] Error:', err);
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
        console.error('[game/client/js/game/mail.js] Error:', err);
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
        console.error('[game/client/js/game/mail.js] Error:', err);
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
        console.error('[game/client/js/game/mail.js] Error:', err);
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
    if (isPickerVisible()) {
        pickerBack(listScreen, showScreen);
        return;
    }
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
            msgNodes = new Map();
            toolbar = null;
            aiHeader = null;
            deleteBtn = null;
            activeAi = null;
            editingMsg = null;
            resetPicker();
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
    const actionsRow = el('div', 'mail-list-actions');
    const composeBtn = el('button', 'mail-compose-btn', t('mail.compose'));
    composeBtn.type = 'button';
    composeBtn.addEventListener('click', showCompose);
    const aiCreateBtn = el('button', 'mail-compose-btn mail-ai-btn', t('ai.create_chat'));
    aiCreateBtn.type = 'button';
    aiCreateBtn.addEventListener('click', () => openModelPicker(ctrl, listScreen, showScreen, null, createAiChat));
    actionsRow.appendChild(composeBtn);
    actionsRow.appendChild(aiCreateBtn);
    listScreen.appendChild(actionsRow);
    listEl = el('div', 'mail-list');
    listScreen.appendChild(listEl);

    chatScreen = el('div', 'panel-screen mail-screen');
    earlierBtn = el('button', 'mail-earlier', t('mail.earlier'));
    earlierBtn.type = 'button';
    earlierBtn.hidden = true;
    earlierBtn.addEventListener('click', loadEarlier);
    chatScreen.appendChild(earlierBtn);
    toolbar = el('div', 'mail-chat-toolbar');
    toolbar.hidden = true;
    aiHeader = buildAiHeader({
        onModel: openAiModelPicker,
        onToggleData: toggleAiData
    });
    aiHeader.root.hidden = true;
    toolbar.appendChild(aiHeader.root);
    deleteBtn = el('button', 'mail-delete-btn', t('mail.delete'));
    deleteBtn.type = 'button';
    deleteBtn.hidden = true;
    deleteBtn.addEventListener('click', deleteActiveChat);
    toolbar.appendChild(deleteBtn);
    chatScreen.appendChild(toolbar);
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
            console.error('[game/client/js/game/mail.js] Error:', err);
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
        if ((typeof push.sender_id === 'number' && push.sender_id !== myId) || messageKind === 'ai') {
            playChatSound(messageKind);
        }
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

export function onAiChunk(push) {
    if (!push || push.request_id == null) return;
    if (!stream || stream.request_id !== push.request_id) return;
    if (typeof push.text !== 'string' || push.text.length === 0) return;
    stream.text += push.text;
    if (stream.bodyEl) {
        stream.bodyEl.replaceChildren(renderFormattedBody(stream.text));
        if (isNearBottom()) scrollToBottom();
    }
}

export function onAiDone(push) {
    if (!push || push.request_id == null) return;
    if (!stream || stream.request_id !== push.request_id) {
        if (push.after_message_id != null && activeConversation === push.conversation_id) {
            removeMessagesAfter(push.after_message_id);
        }
        return;
    }
    const node = stream.node;
    const text = typeof push.body === 'string' ? push.body : stream.text;
    const finished = push.status === 'done' || push.status === 'cancelled';
    if (node) node.remove();
    stream = null;
    updateSendButton();
    if (push.after_message_id != null && activeConversation === push.conversation_id) {
        removeMessagesAfter(push.after_message_id);
    }
    if (activeConversation === push.conversation_id && finished && typeof push.message_id === 'number' && text) {
        appendMessageNode({
            id: push.message_id,
            sender_id: null,
            from_name: push.model_id != null ? getModelName(push.model_id) : aiActiveModelName(),
            kind: 'ai',
            subject: null,
            body: text,
            data: JSON.stringify({ model_id: push.model_id, cancelled: push.status === 'cancelled' || undefined }),
            created_at: typeof push.created_at === 'number' ? push.created_at : Math.floor(Date.now() / 1000)
        });
    } else if (push.status === 'error' && activeConversation === push.conversation_id) {
        showNotification(aiErrorText(push.error), 'error');
    } else if (push.status === 'timeout' && activeConversation === push.conversation_id) {
        showNotification(aiErrorText(push.error), 'error');
    }
    if (msgsEl) {
        scrollToBottom();
        updateNewPill();
    }
    if (aiHeader && activeAi) {
        let headerChanged = false;
        if (typeof push.spent === 'number') {
            activeAi.spent = push.spent;
            headerChanged = true;
        }
        if (typeof push.context_bytes === 'number') {
            activeAi.context_bytes = push.context_bytes;
            headerChanged = true;
        }
        if (typeof push.usage_bytes === 'number') {
            activeAi.usage_bytes = push.usage_bytes;
            headerChanged = true;
        }
        if (typeof push.usage_limit === 'number') {
            activeAi.usage_limit = push.usage_limit;
            headerChanged = true;
        }
        if (headerChanged) aiHeader.update(activeAi);
    }
    loadList();
}

export function onAiTruncated(push) {
    if (!push || typeof push.after_message_id !== 'number') return;
    if (activeConversation !== push.conversation_id) return;
    if (editingMsg && editingMsg.id !== push.after_message_id) cancelEdit();
    removeMessagesAfter(push.after_message_id);
}

export function onMailEdited(push) {
    if (!push || typeof push.message_id !== 'number') return;
    if (activeConversation !== push.conversation_id) return;
    const entry = msgNodes.get(push.message_id);
    if (!entry) return;
    entry.msg.body = typeof push.body === 'string' ? push.body : entry.msg.body;
    if (!entry.msg.data || String(entry.msg.data).indexOf('edited') === -1) entry.msg.data = '{"edited":true}';
    const fresh = renderMessage(entry.msg);
    entry.node.replaceWith(fresh);
}

export function onMailDeleted(push) {
    if (!push || typeof push.conversation_id !== 'number') return;
    if (activeConversation === push.conversation_id) {
        activeConversation = null;
        activeKind = null;
        activeAi = null;
        if (ctrl) {
            ctrl.setTitle(t('mail.title'));
            showScreen(listScreen);
        }
    }
    if (ctrl) loadList();
    else refreshBadge();
}

export async function refreshBadge() {
    try {
        const response = await sendAsyncMessage('mail_list', { page: 1, limit: 1 });
        unreadTotal = (response.data && response.data.unread_total) || 0;
        updateBadge();
    } catch (err) { }
}