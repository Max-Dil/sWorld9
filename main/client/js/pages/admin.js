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
const isActiveInput = document.getElementById('isActive');
const submitBtn = document.getElementById('submitBtn');
const resetBtn = document.getElementById('resetBtn');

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
    isActiveInput.checked = true;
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
    isActiveInput.checked = server.is_active !== false;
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

    const statusBadge = document.createElement('span');
    statusBadge.className = 'badge ' + (server.is_active === false ? 'offline' : 'local');
    statusBadge.textContent = server.is_active === false ? 'Оффлайн' : 'Онлайн';
    meta.appendChild(statusBadge);

    info.appendChild(name);
    info.appendChild(meta);

    const actions = document.createElement('div');
    actions.className = 'server-actions';

    const editBtn = document.createElement('button');
    editBtn.className = 'btn action-btn edit';
    editBtn.textContent = 'Изменить';
    editBtn.addEventListener('click', function () {
        fillForm(server);
        window.scrollTo({ top: 0, behavior: 'smooth' });
    });
    actions.appendChild(editBtn);

    const deleteBtn = document.createElement('button');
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
    const isActive = isActiveInput.checked;

    if (!name || !host || !port) {
        showMessage('Заполните обязательные поля', 'error');
        return;
    }

    const payload = {
        name: name,
        mode: mode,
        host: host,
        port: port,
        is_active: isActive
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
        resetForm();
        loadServers();
    } catch (err) {
        console.error('[admin] submit error:', err);
        showMessage('Не удалось связаться с сервером', 'error');
    } finally {
        submitBtn.disabled = false;
    }
});

updateDomainVisibility();
loadServers();
