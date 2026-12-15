// client/js/pages/admin.js
import { sendAsyncMessage, connectWebSocket } from "/js/game/websockets.js";
import { showNotification } from "/js/game/notifications.js";

const PAGE_LIMIT = 50;
const SEARCH_DEBOUNCE_MS = 400;

document.addEventListener('DOMContentLoaded', async function () {
    const state = {
        page: 1,
        pages: 1,
        query: "",
        selected: null
    };

    let currentUsers = [];

    const usersTable = document.getElementById('usersTable');
    const navOnlineCount = document.getElementById('navOnlineCount');
    const onlineTotal = document.getElementById('onlineTotal');
    const adminName = document.getElementById('adminName');
    const searchInput = document.getElementById('searchInput');
    const refreshBtn = document.getElementById('refreshBtn');
    const prevPageBtn = document.getElementById('prevPageBtn');
    const nextPageBtn = document.getElementById('nextPageBtn');
    const pageInfo = document.getElementById('pageInfo');
    const playerName = document.getElementById('playerName');
    const playerMeta = document.getElementById('playerMeta');
    const playerCard = document.querySelector('.player-card');
    const notifyText = document.getElementById('notifyText');
    const notifyBtn = document.getElementById('notifyBtn');
    const loginAsBtn = document.getElementById('loginAsBtn');
    const incognitoToggle = document.getElementById('incognitoToggle');
    const kickBtn = document.getElementById('kickBtn');

    const currentToken = localStorage.getItem('authToken') || sessionStorage.getItem('authToken');

    if (!currentToken) {
        window.location.href = 'index.html';
        return;
    }

    function formatOnline(seconds) {
        const minutes = Math.max(0, Math.floor(Number(seconds) / 60));
        if (minutes < 60) return window.i18n.t('admin.dur_min', { m: minutes });
        const hours = Math.floor(minutes / 60);
        const rest = String(minutes % 60).padStart(2, '0');
        return window.i18n.t('admin.dur_hour', { h: hours, mm: rest });
    }

    function formatUserId(userId) {
        return 'u_' + userId;
    }

    function renderUsers(users) {
        currentUsers = users;
        const fragment = document.createDocumentFragment();

        if (users.length === 0) {
            const tr = document.createElement('tr');
            tr.className = 'empty';
            const td = document.createElement('td');
            td.colSpan = 4;
            td.textContent = window.i18n.t('admin.no_users');
            tr.appendChild(td);
            fragment.appendChild(tr);
        }

        for (let i = 0; i < users.length; i++) {
            const user = users[i];
            const tr = document.createElement('tr');
            tr.dataset.userId = String(user.user_id);

            const nameTd = document.createElement('td');
            nameTd.className = 'player-name-cell';
            const dot = document.createElement('span');
            dot.className = 'status-dot';
            nameTd.appendChild(dot);
            nameTd.appendChild(document.createTextNode(user.username || '—'));
            if (user.impersonating) {
                const flag = document.createElement('span');
                flag.className = 'incognito-flag';
                flag.textContent = ' · incognito';
                nameTd.appendChild(flag);
            }

            const ipTd = document.createElement('td');
            ipTd.textContent = user.ip || '—';

            const idTd = document.createElement('td');
            idTd.textContent = formatUserId(user.user_id);

            const onlineTd = document.createElement('td');
            onlineTd.textContent = formatOnline(user.online);

            tr.append(nameTd, ipTd, idTd, onlineTd);

            if (state.selected && state.selected.user_id === user.user_id) {
                tr.classList.add('selected');
            }

            fragment.appendChild(tr);
        }

        usersTable.replaceChildren(fragment);
    }

    function renderPager() {
        pageInfo.textContent = window.i18n.t('admin.page_info', { page: state.page, pages: state.pages });
        prevPageBtn.disabled = state.page <= 1;
        nextPageBtn.disabled = state.page >= state.pages;
    }

    function renderPlayerPanel() {
        const user = state.selected;
        if (!user) {
            playerCard.classList.add('locked');
            playerName.textContent = '—';
            playerMeta.textContent = '—';
            return;
        }
        playerCard.classList.remove('locked');
        playerName.textContent = user.username || '—';
        playerMeta.textContent = formatUserId(user.user_id) + ' · ' + (user.ip || '—');
    }

    function selectPlayer(user) {
        state.selected = user;
        for (const tr of usersTable.children) {
            tr.classList.toggle('selected', tr.dataset.userId === String(user.user_id));
        }
        renderPlayerPanel();
    }

    async function loadUsers() {
        const payload = { page: state.page, limit: PAGE_LIMIT };
        if (state.query) payload.query = state.query;

        try {
            const response = await sendAsyncMessage('admin_online', payload);
            const data = response.data || {};
            const users = data.users || [];

            state.page = data.page || 1;
            state.pages = data.pages || 1;

            navOnlineCount.textContent = String(data.count ?? 0);
            onlineTotal.textContent = String(data.count ?? 0);
            adminName.textContent = data.admin_username || '—';

            renderUsers(users);
            renderPager();
        } catch (err) {
            console.error('[game/client/js/pages/admin.js] Error:', err);
            showNotification(String(err?.message || window.i18n.t('ws.connection_error')), 'error');
        }
    }

    function handlePush(data) {
        switch (data.type) {
            case 'admin_notify':
                showNotification(String(data.data || window.i18n.t('admin.notify_received')), 'warning');
                break;
            default:
                break;
        }
    }

    async function sendNotify() {
        const user = state.selected;
        if (!user) return;

        const text = notifyText.value.trim();
        if (!text) {
            showNotification(window.i18n.t('admin.notify_empty'), 'warning');
            return;
        }

        try {
            await sendAsyncMessage('admin_notify', { user_id: user.user_id, text });
            notifyText.value = '';
            showNotification(window.i18n.t('admin.notify_sent'), 'success');
        } catch (err) {
            console.error('[game/client/js/pages/admin.js] Error:', err);
            showNotification(String(err?.message || window.i18n.t('admin.notify_failed')), 'error');
        }
    }

    async function kickPlayer() {
        const user = state.selected;
        if (!user) return;

        if (!window.confirm(window.i18n.t('admin.kick_confirm'))) return;

        try {
            await sendAsyncMessage('admin_kick', { user_id: user.user_id });
            showNotification(window.i18n.t('admin.kicked'), 'success');
            state.selected = null;
            renderPlayerPanel();
            loadUsers();
        } catch (err) {
            console.error('[game/client/js/pages/admin.js] Error:', err);
            showNotification(String(err?.message || window.i18n.t('admin.kick_failed')), 'error');
        }
    }

    async function loginAs() {
        const user = state.selected;
        if (!user) return;

        try {
            const response = await sendAsyncMessage('admin_login_as', { user_id: user.user_id, incognito: incognitoToggle.checked });
            const code = response.data;
            if (!code) {
                showNotification(window.i18n.t('admin.login_as_failed'), 'error');
                return;
            }
            window.location.href = 'game.html?admin_code=' + encodeURIComponent(code);
        } catch (err) {
            console.error('[game/client/js/pages/admin.js] Error:', err);
            showNotification(String(err?.message || window.i18n.t('admin.login_as_failed')), 'error');
        }
    }

    usersTable.addEventListener('click', (event) => {
        const tr = event.target.closest('tr[data-user-id]');
        if (!tr) return;
        const userId = Number(tr.dataset.userId);
        const user = currentUsers.find(item => item.user_id === userId);
        if (user) selectPlayer(user);
    });

    refreshBtn.addEventListener('click', loadUsers);

    prevPageBtn.addEventListener('click', () => {
        if (state.page > 1) {
            state.page -= 1;
            loadUsers();
        }
    });

    nextPageBtn.addEventListener('click', () => {
        if (state.page < state.pages) {
            state.page += 1;
            loadUsers();
        }
    });

    let searchTimer = null;
    searchInput.addEventListener('input', () => {
        clearTimeout(searchTimer);
        searchTimer = setTimeout(() => {
            state.query = searchInput.value.trim();
            state.page = 1;
            loadUsers();
        }, SEARCH_DEBOUNCE_MS);
    });

    searchInput.addEventListener('keydown', (event) => {
        if (event.key !== 'Enter') return;
        clearTimeout(searchTimer);
        state.query = searchInput.value.trim();
        state.page = 1;
        loadUsers();
    });

    notifyBtn.addEventListener('click', sendNotify);
    kickBtn.addEventListener('click', kickPlayer);
    loginAsBtn.addEventListener('click', loginAs);

    window.i18n.apply(document);
    renderPlayerPanel();
    renderPager();

    try {
        await connectWebSocket(handlePush, currentToken);
        loadUsers();
    } catch (err) {
        console.error('[game/client/js/pages/admin.js] Error:', err);
        showNotification(window.i18n.t('ws.connection_error'), 'error');
    }
});