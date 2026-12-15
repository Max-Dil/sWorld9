// client/js/game/chat.js
import { sendAsyncMessage } from '/js/game/websockets.js';
import { t } from '/js/game/panels.js';
import { playSfx } from '/js/game/audio.js';

const MAX_MESSAGES = 100;
const MAX_LENGTH = 200;
const COLOR_RE = /^#[0-9a-fA-F]{3,8}$/;
const BOTTOM_GAP = 50;

let msgsEl = null;
let inputEl = null;
let items = [];
let myId = null;
let localId = 0;

function formatTime(ts) {
    const d = typeof ts === 'number' ? new Date(ts * 1000) : new Date();
    return String(d.getHours()).padStart(2, '0') + ':' + String(d.getMinutes()).padStart(2, '0');
}

function safeColor(color) {
    return typeof color === 'string' && COLOR_RE.test(color) ? color : '#FFFFFF';
}

function isNearBottom() {
    if (!msgsEl) return true;
    return msgsEl.scrollHeight - msgsEl.scrollTop - msgsEl.clientHeight < BOTTOM_GAP;
}

function scrollToBottom() {
    if (!msgsEl) return;
    msgsEl.scrollTop = msgsEl.scrollHeight;
}

function trimMessages() {
    while (items.length >= MAX_MESSAGES) {
        const removed = items.shift();
        if (removed.el) removed.el.remove();
    }
}

function createRow(msg) {
    const row = document.createElement('div');
    row.className = 'chat-message ' + (msg.isSystem ? 'chat-system' : (msg.isOwn ? 'chat-own' : 'chat-other'));
    if (msg.pending) row.classList.add('chat-pending');

    const time = document.createElement('span');
    time.className = 'chat-time';
    time.textContent = '[' + formatTime(msg.time) + ']';
    row.appendChild(time);

    if (msg.isSystem) {
        const text = document.createElement('span');
        text.className = 'chat-text system-text';
        text.textContent = msg.text;
        row.appendChild(text);
        return row;
    }

    const sender = document.createElement('span');
    sender.className = 'chat-sender';
    sender.textContent = (msg.senderName || t('chat.unknown_name')) + ':';
    sender.style.color = safeColor(msg.senderColor);
    row.appendChild(sender);

    const text = document.createElement('span');
    text.className = 'chat-text';
    text.textContent = msg.text;
    row.appendChild(text);

    return row;
}

function appendMessage(msg, scroll = true) {
    if (!msgsEl) return;
    trimMessages();
    const row = createRow(msg);
    msg.el = row;
    items.push(msg);
    msgsEl.appendChild(row);
    if (scroll) scrollToBottom();
}

function addSystemMessage(text) {
    localId = localId - 1;
    appendMessage({
        id: localId,
        isSystem: true,
        text,
        time: Date.now() / 1000
    });
}

function removeMessageById(id) {
    for (let i = 0; i < items.length; i++) {
        if (items[i].id === id) {
            if (items[i].el) items[i].el.remove();
            items.splice(i, 1);
            return;
        }
    }
}

function removeMessagesBySender(senderId) {
    for (let i = items.length - 1; i >= 0; i--) {
        if (items[i].senderId === senderId) {
            if (items[i].el) items[i].el.remove();
            items.splice(i, 1);
        }
    }
}

function onChatPurge(data) {
    if (!data || typeof data.sender_id !== 'number') return;
    removeMessagesBySender(data.sender_id);
}

function formatUntil(until) {
    if (typeof until !== 'number' || until <= 0) return '';
    return formatTime(until);
}

function showCommandResult(data) {
    if (!data || typeof data.command !== 'string') return;
    const key = 'chat.cmd_' + data.command;
    if (data.command === 'ban' || data.command === 'mute') {
        addSystemMessage(t(key, { name: data.username, time: formatUntil(data.until) }));
    } else {
        addSystemMessage(t(key, { name: data.username }));
    }
}

function removePendingByText(text) {
    for (let i = 0; i < items.length; i++) {
        if (items[i].pending && items[i].text === text) {
            if (items[i].el) items[i].el.remove();
            items.splice(i, 1);
            return;
        }
    }
}

function clearChat() {
    items = [];
    if (msgsEl) msgsEl.replaceChildren();
}

async function loadProfile() {
    try {
        const response = await sendAsyncMessage('user_get_data');
        const user = response.data;
        myId = user && typeof user.id === 'number' ? user.id : null;
    } catch (err) {
        console.error('[game/client/js/game/chat.js] Error:', err);
        myId = null;
    }
}

async function loadHistory() {
    try {
        const response = await sendAsyncMessage('chat_history');
        const messages = Array.isArray(response.data) ? response.data : [];
        clearChat();
        for (let i = 0; i < messages.length; i++) {
            const msg = messages[i];
            appendMessage({
                id: msg.id,
                isSystem: msg.type === 'system',
                senderId: msg.sender_id,
                senderName: msg.sender_name,
                senderColor: msg.sender_color,
                text: msg.message,
                time: msg.created_at,
                isOwn: msg.sender_id === myId
            }, false);
        }
        if (messages.length === 0) {
            addSystemMessage(t('chat.welcome_title'));
            addSystemMessage(t('chat.welcome_text'));
        }
        scrollToBottom();
    } catch (err) {
        console.error('[game/client/js/game/chat.js] Error:', err);
        addSystemMessage(String(err?.message || t('chat.history_failed')));
    }
}

function sendCurrent() {
    const text = inputEl.value.trim();
    if (!text || text.length > MAX_LENGTH) return;

    localId = localId - 1;
    const pendingId = localId;

    appendMessage({
        id: pendingId,
        pending: true,
        senderId: myId,
        senderName: t('chat.self_name'),
        senderColor: '#FFFFFF',
        text,
        time: Date.now() / 1000,
        isOwn: true
    });

    sendAsyncMessage('chat_send', { message: text }).then(response => {
        inputEl.value = '';
        playSfx('sfx_msg_out');
        showCommandResult(response?.data);
    }).catch(err => {
        console.error('[game/client/js/game/chat.js] Error:', err);
        removeMessageById(pendingId);
        addSystemMessage(String(err?.message || t('chat.send_failed')));
    });
}

function onChatPush(data, isSystem) {
    if (!data || typeof data.message !== 'string') return;
    if (typeof data.id !== 'number') return;

    const isOwn = !isSystem && data.sender_id === myId;
    if (isOwn) removePendingByText(data.message);
    else playSfx('sfx_msg_in');

    if (items.some(msg => msg.id === data.id)) return;

    const scroll = isNearBottom() || isOwn;

    appendMessage({
        id: data.id,
        isSystem,
        senderId: data.sender_id,
        senderName: isSystem ? null : data.sender_name,
        senderColor: isSystem ? null : data.sender_color,
        text: data.message,
        time: data.created_at,
        isOwn
    }, scroll);
}

async function initChat() {
    if (msgsEl || !document.body) return;

    msgsEl = document.getElementById('chat-msgs');
    inputEl = document.getElementById('chat-input');

    if (inputEl) {
        inputEl.addEventListener('keydown', e => {
            if (e.key === 'Enter') {
                e.preventDefault();
                sendCurrent();
            }
        });
    }

    await loadProfile();
    await loadHistory();
}

export { initChat, onChatPush, onChatPurge };