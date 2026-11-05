const API_BASE = "http://127.0.0.1:8080";

const KEY_TOKEN = 'authToken';
const KEY_USERNAME = 'username';

function getToken() {
    return localStorage.getItem(KEY_TOKEN) || sessionStorage.getItem(KEY_TOKEN);
}

(function () {
    const canvas = document.getElementById('background');
    const ctx = canvas.getContext('2d');
    let animFrame;
    let particles = [];
    let images = [];
    let ready = false;
    let mouse = { x: null, y: null };
    let w, h;

    const sources = [
        'res/images/other/artillery.png',
        'res/images/other/nuclear_artillery.png',
        'res/images/other/recruit.png',
        'res/images/other/rocket_launcher.png',
        'res/images/other/tank.png',
        'res/images/other/unit.png',
        'res/images/cell/capital5.png',
        'res/images/cell/logger4.png',
        'res/images/cell/quarry4.png',
        'res/images/cell/metallurgical4.png',
        'res/images/cell/gold4.png',
        'res/images/cell/housing4.png',
        'res/images/cell/warehouse4.png',
        'res/images/cell/bank4.png',
    ];

    function resize() {
        w = window.innerWidth;
        h = window.innerHeight;
        canvas.width = w;
        canvas.height = h;
        if (ready) populate();
    }

    window.addEventListener('resize', resize);

    function loadAll() {
        const loaded = [];
        const promises = sources.map((src, idx) =>
            new Promise(res => {
                const img = new Image();
                img.crossOrigin = 'anonymous';
                img.src = src;
                img.onload = () => { loaded[idx] = img; res(); };
                img.onerror = () => { loaded[idx] = null; res(); };
            })
        );
        Promise.all(promises).then(() => {
            images = loaded.filter(i => i !== null);
            if (images.length) {
                ready = true;
                resize();
                animate();
            }
        });
    }

    class Particle {
        constructor() {
            this.img = images[Math.floor(Math.random() * images.length)];
            this.size = 22 + Math.random() * 36;
            this.x = Math.random() * w;
            this.y = Math.random() * h;
            this.vx = (Math.random() - 0.5) * 1.0;
            this.vy = (Math.random() - 0.5) * 1.0;
            this.rot = Math.random() * Math.PI * 2;
            this.rotSpeed = (Math.random() - 0.5) * 0.012;
            this.alpha = 0.2 + Math.random() * 0.3;
        }

        move() {
            this.x += this.vx;
            this.y += this.vy;
            this.rot += this.rotSpeed;

            if (mouse.x && mouse.y) {
                const dx = this.x - mouse.x;
                const dy = this.y - mouse.y;
                const dist = Math.hypot(dx, dy);
                if (dist < 130) {
                    const force = (130 - dist) / 130 * 0.2;
                    this.vx += dx * force * 0.012;
                    this.vy += dy * force * 0.012;
                }
            }

            const margin = this.size + 10;
            if (this.x < -margin) this.x = w + margin;
            if (this.x > w + margin) this.x = -margin;
            if (this.y < -margin) this.y = h + margin;
            if (this.y > h + margin) this.y = -margin;

            this.vx *= 0.99;
            this.vy *= 0.99;
        }

        draw() {
            if (!this.img) return;
            ctx.save();
            ctx.globalAlpha = this.alpha;
            ctx.translate(this.x, this.y);
            ctx.rotate(this.rot);
            ctx.drawImage(this.img, -this.size / 2, -this.size / 2, this.size, this.size);
            ctx.restore();
        }
    }

    function populate() {
        if (!w || !h) return;
        const count = Math.min(22, Math.floor((w * h) / 38000));
        particles = Array.from({ length: count }, () => new Particle());
    }

    function animate() {
        if (!ctx) return;
        ctx.clearRect(0, 0, w, h);
        if (ready && particles.length) {
            particles.forEach(p => {
                p.move();
                p.draw();
            });
        }
        animFrame = requestAnimationFrame(animate);
    }

    document.addEventListener('mousemove', e => {
        mouse.x = e.clientX;
        mouse.y = e.clientY;
    });
    document.addEventListener('mouseleave', () => (mouse.x = mouse.y = null));
    document.addEventListener('touchmove', e => {
        if (e.target === canvas || e.target === document.body) {
            if (e.touches[0]) {
                mouse.x = e.touches[0].clientX;
                mouse.y = e.touches[0].clientY;
            }
        }
    }, { passive: true });
    document.addEventListener('touchend', () => (mouse.x = mouse.y = null));

    loadAll();

    window.addEventListener('beforeunload', () => animFrame && cancelAnimationFrame(animFrame));
})();

const messageContainer = document.getElementById('messageContainer');
const serverList = document.getElementById('serverList');
const form = document.getElementById('serverForm');
const serverIdInput = document.getElementById('serverId');
const nameInput = document.getElementById('name');
const modeInput = document.getElementById('mode');
const hostInput = document.getElementById('host');
const portInput = document.getElementById('port');
const domainInput = document.getElementById('domain');
const domainGroup = document.getElementById('domainGroup');
const maxPlayersInput = document.getElementById('maxPlayers');
const isPremiumInput = document.getElementById('isPremium');
const submitBtn = document.getElementById('submitBtn');
const resetBtn = document.getElementById('resetBtn');
const userList = document.getElementById('userList');

const userSearch = document.getElementById('userSearch');
const userSort = document.getElementById('userSort');
const userFilterAdmin = document.getElementById('userFilterAdmin');
const userFilterPremium = document.getElementById('userFilterPremium');
const applyUserFiltersBtn = document.getElementById('applyUserFilters');

const tabButtons = document.querySelectorAll('.tab-btn');
const tabPanels = document.querySelectorAll('.tab-panel');

tabButtons.forEach(btn => {
    btn.addEventListener('click', function () {
        const target = btn.dataset.tab;
        tabButtons.forEach(b => b.classList.toggle('active', b === btn));
        tabPanels.forEach(p => p.classList.toggle('active', p.id === 'tab-' + target));
        closeAllMenus();
    });
});

function closeAllMenus() {
    document.querySelectorAll('.menu-dropdown.open').forEach(m => {
        m.classList.remove('open');
        m.classList.remove('drop-up');
    });
    document.querySelectorAll('.menu-toggle.active').forEach(t => t.classList.remove('active'));
}

document.addEventListener('click', closeAllMenus);
document.addEventListener('keydown', e => {
    if (e.key === 'Escape') closeAllMenus();
});
window.addEventListener('scroll', closeAllMenus, true);
window.addEventListener('resize', closeAllMenus);

if (applyUserFiltersBtn) {
    applyUserFiltersBtn.addEventListener('click', function () {
        loadUsers(1);
    });
}

if (userSearch) {
    userSearch.addEventListener('keypress', function (e) {
        if (e.key === 'Enter') {
            loadUsers(1);
        }
    });
}

function showMessage(text, type) {
    messageContainer.innerHTML = '';
    const el = document.createElement('div');
    el.className = 'message ' + type;
    el.textContent = text;
    messageContainer.appendChild(el);

    if (type !== 'success') {
        setTimeout(() => {
            el.style.opacity = '0';
            el.style.transition = 'opacity 0.5s';
            setTimeout(() => {
                if (messageContainer.contains(el)) el.remove();
            }, 500);
        }, 5000);
    }
}

function authHeaders() {
    return {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ' + (getToken() || '')
    };
}

function formatMode(mode) {
    return mode === 'local' ? 'Локальный' : 'Публичный';
}

function updateDomainVisibility() {
    const isPublic = modeInput.value === 'public';
    domainGroup.style.display = isPublic ? '' : 'none';
}

modeInput.addEventListener('change', updateDomainVisibility);

function resetForm() {
    serverIdInput.value = '';
    nameInput.value = '';
    modeInput.value = 'local';
    hostInput.value = '';
    portInput.value = '';
    domainInput.value = '';
    maxPlayersInput.value = '';
    isPremiumInput.checked = false;
    submitBtn.textContent = 'Создать сервер';
    updateDomainVisibility();
}

resetBtn.addEventListener('click', resetForm);

function fillForm(server) {
    serverIdInput.value = server.id;
    nameInput.value = server.name || '';
    modeInput.value = server.mode || 'local';
    hostInput.value = server.host || '';
    portInput.value = server.port || '';
    domainInput.value = server.domain || '';
    maxPlayersInput.value = server.max_players || '';
    isPremiumInput.checked = server.is_premium === true;
    submitBtn.textContent = 'Сохранить';
    updateDomainVisibility();
}

function createServerCard(server) {
    const card = document.createElement('div');
    card.className = 'server-card';

    const info = document.createElement('div');
    info.className = 'server-info';

    const name = document.createElement('div');
    name.className = 'server-name';
    name.textContent = (server.name || 'Без названия') + ' #' + server.id;

    const meta = document.createElement('div');
    meta.className = 'server-meta';

    const modeBadge = document.createElement('span');
    modeBadge.className = 'badge ' + (server.mode === 'local' ? 'local' : 'public');
    modeBadge.textContent = formatMode(server.mode);
    meta.appendChild(modeBadge);

    const addr = document.createElement('span');
    if (server.mode === 'public' && server.domain) {
        addr.textContent = server.domain;
    } else {
        addr.textContent = (server.host || '') + ':' + (server.port || '');
    }
    meta.appendChild(addr);

    const players = document.createElement('span');
    players.textContent = 'Лимит: ' + (server.max_players || 0);
    meta.appendChild(players);

    if (server.is_premium === true) {
        const statusBadge = document.createElement('span');
        statusBadge.className = 'badge premium';
        statusBadge.textContent = 'Премиум';
        meta.appendChild(statusBadge);
    }

    info.appendChild(name);
    info.appendChild(meta);

    const actions = document.createElement('div');
    actions.className = 'server-actions';

    const editBtn = document.createElement('button');
    editBtn.type = 'button';
    editBtn.className = 'btn action-btn edit';
    editBtn.textContent = 'Изменить';
    editBtn.addEventListener('click', function () {
        fillForm(server);
        serverList.parentElement.scrollIntoView({ behavior: 'smooth', block: 'start' });
    });
    actions.appendChild(editBtn);

    const deleteBtn = document.createElement('button');
    deleteBtn.type = 'button';
    deleteBtn.className = 'btn action-btn delete';
    deleteBtn.textContent = 'Удалить';
    deleteBtn.addEventListener('click', function () {
        removeServer(server.id);
    });
    actions.appendChild(deleteBtn);

    card.appendChild(info);
    card.appendChild(actions);

    return card;
}

async function loadServers() {
    serverList.innerHTML = '<div class="loading">Загрузка серверов...</div>';

    try {
        const response = await fetch(API_BASE + '/admin/servers', {
            headers: authHeaders()
        });

        if (response.status === 401 || response.status === 403) {
            showMessage('У вас нет прав администратора', 'error');
            serverList.innerHTML = '';
            return;
        }

        if (!response.ok) {
            throw new Error('HTTP ' + response.status);
        }

        const servers = await response.json();

        serverList.innerHTML = '';

        if (!Array.isArray(servers) || servers.length === 0) {
            const empty = document.createElement('div');
            empty.className = 'loading';
            empty.textContent = 'Серверы пока не созданы.';
            serverList.appendChild(empty);
            return;
        }

        servers.forEach(function (server) {
            serverList.appendChild(createServerCard(server));
        });
    } catch (err) {
        console.error('[admin] loadServers error:', err);
        serverList.innerHTML = '';
        showMessage('Не удалось загрузить список серверов', 'error');
    }
}

async function removeServer(id) {
    if (!confirm('Удалить сервер #' + id + '?')) return;

    try {
        const response = await fetch(API_BASE + '/admin/servers/' + id, {
            method: 'DELETE',
            headers: authHeaders()
        });

        if (!response.ok) {
            const data = await response.json().catch(() => ({}));
            showMessage(data.message || 'Не удалось удалить сервер', 'error');
            return;
        }

        if (serverIdInput.value === String(id)) {
            resetForm();
        }

        showMessage('Сервер удалён', 'success');
        loadServers();
    } catch (err) {
        console.error('[admin] removeServer error:', err);
        showMessage('Не удалось связаться с сервером', 'error');
    }
}

form.addEventListener('submit', async function (e) {
    e.preventDefault();

    const id = serverIdInput.value;
    const name = nameInput.value.trim();
    const mode = modeInput.value;
    const host = hostInput.value.trim();
    const port = parseInt(portInput.value, 10);
    const domain = domainInput.value.trim();
    const maxPlayers = maxPlayersInput.value ? parseInt(maxPlayersInput.value, 10) : undefined;
    const isPremium = isPremiumInput.checked;

    if (!name || !host || !port) {
        showMessage('Заполните обязательные поля', 'error');
        return;
    }

    const payload = {
        name: name,
        mode: mode,
        host: host,
        port: port,
        is_premium: isPremium
    };

    if (maxPlayers) {
        payload.max_players = maxPlayers;
    }

    if (mode === 'public') {
        payload.domain = domain;
    }

    const isEdit = id !== '';
    const url = isEdit ? API_BASE + '/admin/servers/' + id : API_BASE + '/admin/servers';
    const method = isEdit ? 'PUT' : 'POST';

    submitBtn.disabled = true;

    try {
        const response = await fetch(url, {
            method: method,
            headers: authHeaders(),
            body: JSON.stringify(payload)
        });

        const data = await response.json().catch(() => ({}));

        if (!response.ok) {
            showMessage(data.message || 'Не удалось сохранить сервер', 'error');
            submitBtn.disabled = false;
            return;
        }

        showMessage(isEdit ? 'Сервер обновлён' : 'Сервер создан', 'success');

        if (!isEdit) {
            resetForm();
        }

        loadServers();
    } catch (err) {
        console.error('[admin] submit error:', err);
        showMessage('Не удалось связаться с сервером', 'error');
    } finally {
        submitBtn.disabled = false;
    }
});

function createMenuButton(label, className, onClick) {
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'menu-item' + (className ? ' ' + className : '');
    btn.textContent = label;
    btn.addEventListener('click', function (e) {
        e.stopPropagation();
        closeAllMenus();
        onClick();
    });
    return btn;
}

function createUserCard(user) {
    const card = document.createElement('div');
    card.className = 'user-card';

    const info = document.createElement('div');
    info.className = 'server-info';

    const name = document.createElement('div');
    name.className = 'server-name';
    name.textContent = (user.username || 'Без имени') + ' #' + user.id;

    const meta = document.createElement('div');
    meta.className = 'server-meta';

    const adminBadge = document.createElement('span');
    adminBadge.className = 'badge ' + (user.is_admin ? 'premium' : 'offline');
    adminBadge.textContent = user.is_admin ? 'Админ' : 'Не админ';
    meta.appendChild(adminBadge);

    const premiumBadge = document.createElement('span');
    premiumBadge.className = 'badge ' + (user.is_premium ? 'premium' : 'public');
    premiumBadge.textContent = user.is_premium ? 'Премиум' : 'Базовый';
    meta.appendChild(premiumBadge);

    const sessionBadge = document.createElement('span');
    sessionBadge.className = 'badge ' + (user.session_active ? 'local' : 'offline');
    sessionBadge.textContent = user.session_active ? 'Онлайн' : 'Оффлайн';
    meta.appendChild(sessionBadge);

    const tg = document.createElement('span');
    tg.textContent = 'TG: ' + (user.telegram || user.tg_chat_id || '—');
    meta.appendChild(tg);

    info.appendChild(name);
    info.appendChild(meta);

    const menuWrap = document.createElement('div');
    menuWrap.className = 'user-menu';

    const toggle = document.createElement('button');
    toggle.type = 'button';
    toggle.className = 'menu-toggle';
    toggle.textContent = '⋮';
    toggle.setAttribute('aria-label', 'Действия с пользователем');

    const dropdown = document.createElement('div');
    dropdown.className = 'menu-dropdown';

    dropdown.appendChild(createMenuButton(
        user.is_admin ? 'Снять админа' : 'Дать админку',
        user.is_admin ? 'danger' : 'success',
        function () { updateUser(user.id, { is_admin: !user.is_admin }); }
    ));

    dropdown.appendChild(createMenuButton(
        user.is_premium ? 'Снять премиум' : 'Дать премиум',
        user.is_premium ? 'danger' : 'success',
        function () { updateUser(user.id, { is_premium: !user.is_premium }); }
    ));

    dropdown.appendChild(createMenuButton('Изменить TG', '', function () {
        editUserTelegram(user);
    }));

    dropdown.appendChild(createMenuButton('Показать сессию', '', function () {
        showUserSession(user.id);
    }));

    dropdown.appendChild(createMenuButton('Удалить', 'danger', function () {
        removeUser(user.id);
    }));

    toggle.addEventListener('click', function (e) {
        e.stopPropagation();
        const isOpen = dropdown.classList.contains('open');
        closeAllMenus();
        if (isOpen) return;

        dropdown.classList.add('open');
        toggle.classList.add('active');

        const rect = dropdown.getBoundingClientRect();
        const spaceBelow = window.innerHeight - rect.bottom;
        const spaceAbove = rect.top - 10;

        if (spaceBelow < 12 && spaceAbove > spaceBelow) {
            dropdown.classList.add('drop-up');
        }
    });

    menuWrap.appendChild(toggle);
    menuWrap.appendChild(dropdown);

    card.appendChild(info);
    card.appendChild(menuWrap);

    return card;
}

let currentUsersPage = 1;
const USERS_PER_PAGE = 50;
let usersTotal = 0;

async function loadUsers(page) {
    const targetPage = page || currentUsersPage;

    userList.innerHTML = '<div class="loading">Загрузка пользователей...</div>';

    try {
        const queryParams = new URLSearchParams();
        queryParams.set('page', targetPage);
        queryParams.set('limit', USERS_PER_PAGE);

        if (userSearch && userSearch.value.trim()) {
            queryParams.set('search', userSearch.value.trim());
        }

        if (userSort) {
            const sortParts = userSort.value.split('_');
            queryParams.set('sort_by', sortParts.slice(0, -1).join('_') || sortParts[0]);
            queryParams.set('sort_order', sortParts[sortParts.length - 1]);
        }

        if (userFilterAdmin && userFilterAdmin.value) {
            queryParams.set('is_admin', userFilterAdmin.value);
        }

        if (userFilterPremium && userFilterPremium.value) {
            queryParams.set('is_premium', userFilterPremium.value);
        }

        const response = await fetch(API_BASE + '/admin/users?' + queryParams.toString(), {
            headers: authHeaders()
        });

        if (response.status === 401 || response.status === 403) {
            userList.innerHTML = '';
            return;
        }

        if (!response.ok) {
            throw new Error('HTTP ' + response.status);
        }

        const data = await response.json();

        userList.innerHTML = '';

        currentUsersPage = data.page || 1;
        usersTotal = data.total || 0;

        if (!data.users || data.users.length === 0) {
            const empty = document.createElement('div');
            empty.className = 'loading';
            empty.textContent = 'Пользователи не найдены.';
            userList.appendChild(empty);
            renderUsersPagination();
            return;
        }

        data.users.forEach(function (user) {
            userList.appendChild(createUserCard(user));
        });

        renderUsersPagination();
    } catch (err) {
        console.error('[admin] loadUsers error:', err);
        userList.innerHTML = '';
        showMessage('Не удалось загрузить список пользователей', 'error');
    }
}

function renderUsersPagination() {
    const totalPages = Math.max(1, Math.ceil(usersTotal / USERS_PER_PAGE));
    const pagination = document.getElementById('usersPagination');
    if (!pagination) return;

    pagination.innerHTML = '';

    if (totalPages <= 1) return;

    const prevBtn = document.createElement('button');
    prevBtn.type = 'button';
    prevBtn.className = 'btn action-btn edit';
    prevBtn.textContent = 'Назад';
    prevBtn.disabled = currentUsersPage <= 1;
    prevBtn.addEventListener('click', function () {
        loadUsers(currentUsersPage - 1);
    });
    pagination.appendChild(prevBtn);

    const info = document.createElement('span');
    info.className = 'pagination-info';
    info.textContent = currentUsersPage + ' / ' + totalPages;
    pagination.appendChild(info);

    const nextBtn = document.createElement('button');
    nextBtn.type = 'button';
    nextBtn.className = 'btn action-btn edit';
    nextBtn.textContent = 'Вперёд';
    nextBtn.disabled = currentUsersPage >= totalPages;
    nextBtn.addEventListener('click', function () {
        loadUsers(currentUsersPage + 1);
    });
    pagination.appendChild(nextBtn);
}

async function updateUser(id, payload) {
    try {
        const response = await fetch(API_BASE + '/admin/users/' + id, {
            method: 'PUT',
            headers: authHeaders(),
            body: JSON.stringify(payload)
        });

        const data = await response.json().catch(() => ({}));

        if (!response.ok) {
            showMessage(data.message || 'Не удалось обновить пользователя', 'error');
            return;
        }

        showMessage('Пользователь обновлён', 'success');
        loadUsers();
    } catch (err) {
        console.error('[admin] updateUser error:', err);
        showMessage('Не удалось связаться с сервером', 'error');
    }
}

function editUserTelegram(user) {
    const telegram = prompt('Введите telegram username (без @):', user.telegram || '');
    if (telegram === null) return;

    const chatIdStr = prompt('Введите chat id:', user.tg_chat_id || '');
    if (chatIdStr === null) return;

    const payload = {};
    if (telegram.trim()) payload.telegram = telegram.trim();
    if (chatIdStr.trim()) payload.tg_chat_id = parseInt(chatIdStr.trim(), 10);

    if (Object.keys(payload).length === 0) {
        showMessage('Ничего не введено', 'error');
        return;
    }

    updateUser(user.id, payload);
}

async function showUserSession(id) {
    try {
        const response = await fetch(API_BASE + '/admin/users/' + id + '/session', {
            headers: authHeaders()
        });

        const data = await response.json().catch(() => ({}));

        if (!response.ok) {
            showMessage(data.message || 'Не удалось получить сессию', 'error');
            return;
        }

        let msg = 'Сессия ' + (data.active ? 'активна' : 'не активна');
        if (data.active && data.token) {
            msg += '\nТокен: ' + data.token;
            if (confirm(msg + '\n\nЗавершить сессию?')) {
                endUserSession(id);
            }
            return;
        }

        alert(msg);
    } catch (err) {
        console.error('[admin] showUserSession error:', err);
        showMessage('Не удалось связаться с сервером', 'error');
    }
}

async function endUserSession(id) {
    try {
        const response = await fetch(API_BASE + '/admin/users/' + id + '/session', {
            method: 'DELETE',
            headers: authHeaders()
        });

        const data = await response.json().catch(() => ({}));

        if (!response.ok) {
            showMessage(data.message || 'Не удалось завершить сессию', 'error');
            return;
        }

        showMessage('Сессия завершена', 'success');
        loadUsers();
    } catch (err) {
        console.error('[admin] endUserSession error:', err);
        showMessage('Не удалось связаться с сервером', 'error');
    }
}

async function removeUser(id) {
    if (!confirm('Удалить пользователя #' + id + '?')) return;

    try {
        const response = await fetch(API_BASE + '/admin/users/' + id, {
            method: 'DELETE',
            headers: authHeaders()
        });

        const data = await response.json().catch(() => ({}));

        if (!response.ok) {
            showMessage(data.message || 'Не удалось удалить пользователя', 'error');
            return;
        }

        showMessage('Пользователь удалён', 'success');
        loadUsers();
    } catch (err) {
        console.error('[admin] removeUser error:', err);
        showMessage('Не удалось связаться с сервером', 'error');
    }
}

updateDomainVisibility();
loadServers();
loadUsers();