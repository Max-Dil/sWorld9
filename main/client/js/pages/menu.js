// client/js/pages/menu.js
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
                img.onload = () => {
                    loaded[idx] = img;
                    res();
                };
                img.onerror = () => {
                    loaded[idx] = null;
                    res();
                };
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
        particles = Array.from({
            length: count
        }, () => new Particle());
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
const serverCount = document.getElementById('serverCount');

let currentUser = null;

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

function formatMode(mode) {
    return mode === 'local' ? i18n.t('menu.mode_local') : i18n.t('menu.mode_public');
}

function buildHealthUrl(server) {
    if (server.mode === 'public' && server.domain) {
        return 'https://' + server.domain + '/health';
    }
    return 'http://' + server.host + ':' + server.port + '/health';
}

async function checkServerHealth(server) {
    const url = buildHealthUrl(server);
    try {
        const controller = new AbortController();
        const timer = setTimeout(() => controller.abort(), 3000);
        const res = await fetch(url, { signal: controller.signal });
        clearTimeout(timer);
        return res.ok;
    } catch (err) {
        return false;
    }
}

function buildGameUrl(server, code) {
    if (server.mode === 'public' && server.domain) {
        return 'https://' + server.domain + '/index.html?code=' + encodeURIComponent(code);
    }

    const protocol = window.location.protocol;
    const host = server.host || window.location.hostname;
    const port = server.port ? ':' + server.port : '';

    return protocol + '//' + host + port + '/index.html?code=' + encodeURIComponent(code);
}

async function connectToServer(server, playBtn) {
    const token = getToken();

    if (!token) {
        window.location.href = 'login.html';
        return;
    }

    if (playBtn) {
        playBtn.disabled = true;
        playBtn.textContent = i18n.t('menu.connecting');
    }

    try {
        const response = await fetch(API_BASE + '/server/connect', {
            headers: { 'Authorization': 'Bearer ' + token }
        });

        if (response.status === 401) {
            localStorage.removeItem(KEY_TOKEN);
            sessionStorage.removeItem(KEY_TOKEN);
            window.location.href = 'login.html';
            return;
        }

        const data = await response.json().catch(() => null);

        if (!response.ok) {
            throw new Error((data && data.code) ? i18n.t(data.code) : i18n.t('menu.err_no_code'));
        }

        if (!data || !data.code) {
            throw new Error(i18n.t('menu.err_no_code'));
        }

        const gameUrl = buildGameUrl(server, data.code);
        const newWindow = window.open(gameUrl, '_blank');

        if (!newWindow || newWindow.closed || typeof newWindow.closed === 'undefined') {
            if (confirm(i18n.t('menu.err_popup'))) {
                window.location.href = gameUrl;
            }
        }
    } catch (err) {
        console.error('[menu] connectToServer error:', err);
        showMessage(err.message || i18n.t('menu.err_auth_silent'), 'error');
    } finally {
        if (playBtn) {
            playBtn.disabled = false;
            playBtn.textContent = i18n.t('menu.play');
        }
    }
}

function createServerCard(server) {
    const card = document.createElement('div');
    card.className = 'server-card';

    const info = document.createElement('div');
    info.className = 'server-info';

    const name = document.createElement('div');
    name.className = 'server-name';
    name.textContent = server.name || i18n.t('menu.unnamed');

    const meta = document.createElement('div');
    meta.className = 'server-meta';

    const modeBadge = document.createElement('span');
    modeBadge.className = 'badge ' + (server.mode === 'local' ? 'local' : 'public');
    modeBadge.textContent = formatMode(server.mode);
    meta.appendChild(modeBadge);

    if (server.mode === 'public' && server.domain) {
        const domain = document.createElement('span');
        domain.textContent = server.domain;
        meta.appendChild(domain);
    } else {
        const addr = document.createElement('span');
        addr.textContent = (server.host || '') + ':' + (server.port || '');
        meta.appendChild(addr);
    }

    const players = document.createElement('span');
    players.textContent = i18n.t('menu.online', {max: server.max_players || 0});
    meta.appendChild(players);

    info.appendChild(name);
    info.appendChild(meta);

    const actions = document.createElement('div');
    actions.className = 'server-actions';

    const isPremiumServer = server.is_premium === true;
    const isPremiumUser = !!(currentUser && currentUser.is_premium);

    if (isPremiumServer) {
        card.classList.add('premium');
    }

    const statusBadge = document.createElement('span');
    actions.appendChild(statusBadge);

    const playBtn = document.createElement('button');
    playBtn.className = 'btn play-btn';
    playBtn.textContent = i18n.t('menu.play');
    playBtn.addEventListener('click', function () {
        connectToServer(server, playBtn);
    });
    actions.appendChild(playBtn);

    card.appendChild(info);
    card.appendChild(actions);

    checkServerHealth(server).then(function (alive) {
        if (alive) {
            statusBadge.className = 'badge local';
            statusBadge.textContent = i18n.t('menu.status_online');
            playBtn.classList.remove('offline');
        } else {
            statusBadge.className = 'badge offline';
            statusBadge.textContent = i18n.t('menu.status_offline');
            playBtn.classList.add('offline');
        }

        if (isPremiumServer && !isPremiumUser) {
            statusBadge.className = 'badge premium';
            statusBadge.textContent = i18n.t('menu.premium');
            playBtn.classList.add('offline');
            playBtn.title = i18n.t('menu.premium_only');
        }
    });

    return card;
}

async function loadProfile() {
    const token = getToken();
    if (!token) {
        window.location.href = 'login.html';
        return null;
    }

    try {
        const response = await fetch(API_BASE + '/user/profile', {
            headers: { 'Authorization': 'Bearer ' + token }
        });

        if (response.status === 401) {
            localStorage.removeItem(KEY_TOKEN);
            sessionStorage.removeItem(KEY_TOKEN);
            window.location.href = 'login.html';
            return null;
        }

        if (!response.ok) {
            throw new Error('HTTP ' + response.status);
        }

        const user = await response.json();
        currentUser = user;

        document.getElementById('profileUsername').textContent = user.username || '-';

        const initial = (user.username || '?').trim().charAt(0).toUpperCase();
        document.getElementById('profileAvatar').textContent = initial || '?';

        const premiumEl = document.getElementById('profilePremium');
        if (user.is_premium) {
            premiumEl.textContent = i18n.t('menu.premium');
            premiumEl.className = 'profile-status premium';
        } else {
            premiumEl.textContent = i18n.t('menu.basic');
            premiumEl.className = 'profile-status';
        }

        document.getElementById('profileTelegram').textContent = user.telegram || i18n.t('menu.not_set');
        document.getElementById('profileChatId').textContent = user.tg_chat_id || i18n.t('menu.not_set');

        return user;
    } catch (err) {
        console.error('[menu] loadProfile error:', err);
        return null;
    }
}

async function loadServers() {
    serverList.innerHTML = '<div class="loading">' + i18n.t('menu.loading') + '</div>';

    try {
        const response = await fetch(API_BASE + '/server/all');

        if (!response.ok) {
            throw new Error('HTTP ' + response.status);
        }

        const servers = await response.json();

        serverList.innerHTML = '';

        if (!Array.isArray(servers) || servers.length === 0) {
            serverCount.textContent = '0';
            const empty = document.createElement('div');
            empty.className = 'loading';
            empty.textContent = i18n.t('menu.no_servers');
            serverList.appendChild(empty);
            return;
        }

        serverCount.textContent = String(servers.length);

        servers.forEach(function (server) {
            serverList.appendChild(createServerCard(server));
        });
    } catch (err) {
        console.error('[menu] loadServers error:', err);
        serverList.innerHTML = '';
        serverCount.textContent = '0';
        showMessage(i18n.t('menu.err_list'), 'error');
    }
}

function openTelegramModal() {
    const chatInput = document.getElementById('inputChatId');
    const usernameInput = document.getElementById('inputTelegram');

    chatInput.value = (currentUser && currentUser.tg_chat_id) ? currentUser.tg_chat_id : '';
    usernameInput.value = (currentUser && currentUser.telegram) ? currentUser.telegram : '';

    document.getElementById('telegramModal').classList.remove('hidden');
}

function closeTelegramModal() {
    document.getElementById('telegramModal').classList.add('hidden');
}

async function saveTelegramData() {
    const token = getToken();
    if (!token) {
        window.location.href = 'login.html';
        return;
    }

    const chatInput = document.getElementById('inputChatId');
    const usernameInput = document.getElementById('inputTelegram');

    const chatIdStr = chatInput.value.trim();
    const username = usernameInput.value.trim();

    const tg_chat_id = chatIdStr ? parseInt(chatIdStr, 10) : null;
    const telegram = username || null;

    if (!tg_chat_id && !telegram) {
        showMessage(i18n.t('menu.err_tg_required'), 'error');
        return;
    }

    if (chatIdStr && (isNaN(tg_chat_id) || tg_chat_id <= 0)) {
        showMessage(i18n.t('menu.err_chat_id_number'), 'error');
        return;
    }

    try {
        const response = await fetch(API_BASE + '/user/telegram', {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer ' + token
            },
            body: JSON.stringify({ telegram: telegram, tg_chat_id: tg_chat_id })
        });

        if (response.ok) {
            const data = await response.json();
            if (data.user) {
                currentUser = data.user;
            }
            document.getElementById('profileTelegram').textContent = telegram || i18n.t('menu.not_set');
            document.getElementById('profileChatId').textContent = tg_chat_id || i18n.t('menu.not_set');
            closeTelegramModal();
            showMessage(i18n.t('menu.tg_bound'), 'success');
        } else if (response.status === 401) {
            localStorage.removeItem(KEY_TOKEN);
            sessionStorage.removeItem(KEY_TOKEN);
            window.location.href = 'login.html';
        } else {
            const data = await response.json().catch(() => ({}));
            showMessage((data && data.code) ? i18n.t(data.code) : i18n.t('menu.err_save'), 'error');
        }
    } catch (err) {
        showMessage(i18n.t('menu.err_no_connection'), 'error');
    }
}

document.getElementById('logoutBtn').addEventListener('click', function (e) {
    e.preventDefault();
    localStorage.removeItem(KEY_TOKEN);
    localStorage.removeItem(KEY_USERNAME);
    sessionStorage.removeItem(KEY_TOKEN);
    sessionStorage.removeItem(KEY_USERNAME);
    window.location.href = 'index.html';
});

document.getElementById('refreshBtn').addEventListener('click', function () {
    loadServers();
});

document.getElementById('telegramGroup').addEventListener('click', openTelegramModal);
document.getElementById('chatIdGroup').addEventListener('click', openTelegramModal);
document.getElementById('saveTelegramBtn').addEventListener('click', saveTelegramData);
document.getElementById('cancelTelegramBtn').addEventListener('click', closeTelegramModal);
document.getElementById('telegramModal').addEventListener('click', function (e) {
    if (e.target === this) closeTelegramModal();
});

(async function init() {
    const user = await loadProfile();
    if (user === null && !getToken()) {
        return;
    }
    loadServers();
})();