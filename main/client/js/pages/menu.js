// client/js/pages/menu.js
const API_BASE = "";

const KEY_TOKEN = 'authToken';
const KEY_USERNAME = 'username';

function getToken() {
    return localStorage.getItem(KEY_TOKEN) || sessionStorage.getItem(KEY_TOKEN);
}

(function () {
    const canvas = document.getElementById('background');
    const ctx = canvas.getContext('2d');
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

    const mouse = { x: null, y: null };
    const particles = [];
    let images = [];
    let loaded = 0;
    let ready = false;
    let animFrame = 0;
    let w = 0;
    let h = 0;

    function populate() {
        if (!w || !h) return;
        particles.length = 0;
        const count = Math.min(22, Math.floor((w * h) / 38000));
        for (let i = 0; i < count; i++) {
            particles.push({
                img: images[Math.floor(Math.random() * images.length)],
                size: 22 + Math.random() * 36,
                x: Math.random() * w,
                y: Math.random() * h,
                vx: (Math.random() - 0.5),
                vy: (Math.random() - 0.5),
                rot: Math.random() * Math.PI * 2,
                rotSpeed: (Math.random() - 0.5) * 0.012,
                alpha: 0.2 + Math.random() * 0.3
            });
        }
    }

    function resize() {
        w = window.innerWidth;
        h = window.innerHeight;
        canvas.width = w;
        canvas.height = h;
        if (ready) populate();
    }

    function animate() {
        ctx.clearRect(0, 0, w, h);
        for (let i = 0; i < particles.length; i++) {
            const p = particles[i];
            p.x += p.vx;
            p.y += p.vy;
            p.rot += p.rotSpeed;
            if (mouse.x && mouse.y) {
                const dx = p.x - mouse.x;
                const dy = p.y - mouse.y;
                const dist = Math.hypot(dx, dy);
                if (dist < 130) {
                    const force = (130 - dist) / 130 * 0.2;
                    p.vx += dx * force * 0.012;
                    p.vy += dy * force * 0.012;
                }
            }
            const margin = p.size + 10;
            if (p.x < -margin) p.x = w + margin;
            if (p.x > w + margin) p.x = -margin;
            if (p.y < -margin) p.y = h + margin;
            if (p.y > h + margin) p.y = -margin;
            p.vx *= 0.99;
            p.vy *= 0.99;
            ctx.save();
            ctx.globalAlpha = p.alpha;
            ctx.translate(p.x, p.y);
            ctx.rotate(p.rot);
            ctx.drawImage(p.img, -p.size / 2, -p.size / 2, p.size, p.size);
            ctx.restore();
        }
        animFrame = requestAnimationFrame(animate);
    }

    const loadedImages = new Array(sources.length);
    const onImageLoaded = () => {
        loaded++;
        if (loaded < sources.length) return;
        images = loadedImages.filter(image => image !== null);
        if (!images.length) return;
        ready = true;
        resize();
        animate();
    };

    for (let i = 0; i < sources.length; i++) {
        const img = new Image();
        img.crossOrigin = 'anonymous';
        const index = i;
        img.onload = () => {
            loadedImages[index] = img;
            onImageLoaded();
        };
        img.onerror = () => {
            loadedImages[index] = null;
            onImageLoaded();
        };
        img.src = sources[i];
    }

    window.addEventListener('resize', resize);
    document.addEventListener('mousemove', e => {
        mouse.x = e.clientX;
        mouse.y = e.clientY;
    });
    document.addEventListener('mouseleave', () => {
        mouse.x = null;
        mouse.y = null;
    });
    document.addEventListener('touchmove', e => {
        if ((e.target === canvas || e.target === document.body) && e.touches[0]) {
            mouse.x = e.touches[0].clientX;
            mouse.y = e.touches[0].clientY;
        }
    }, { passive: true });
    document.addEventListener('touchend', () => {
        mouse.x = null;
        mouse.y = null;
    });
    window.addEventListener('beforeunload', () => {
        if (animFrame) cancelAnimationFrame(animFrame);
    });
})();

const messageContainer = document.getElementById('messageContainer');
const serverList = document.getElementById('serverList');
const serverCount = document.getElementById('serverCount');

let currentUser = null;

function showMessage(text, type) {
    messageContainer.innerHTML = '';
    const message = document.createElement('div');
    message.className = 'message ' + type;
    message.textContent = text;
    messageContainer.appendChild(message);

    if (type !== 'success') {
        setTimeout(() => {
            if (!messageContainer.contains(message)) return;
            message.style.opacity = '0';
            message.style.transition = 'opacity 0.5s';
            setTimeout(() => {
                if (messageContainer.contains(message)) message.remove();
            }, 500);
        }, 5000);
    }
}

async function checkServerHealth(server) {
    const url = (server.mode === 'public' && server.domain)
        ? 'https://' + server.domain + '/health'
        : 'http://' + server.host + ':' + server.port + '/health';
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

async function loadServerOnline(server, players) {
    const url = (server.mode === 'public' && server.domain)
        ? 'https://' + server.domain + '/game/online'
        : 'http://' + server.host + ':' + server.port + '/game/online';
    try {
        const controller = new AbortController();
        const timer = setTimeout(() => controller.abort(), 3000);
        const res = await fetch(url, { signal: controller.signal });
        clearTimeout(timer);
        if (!res.ok) return;
        const data = await res.json().catch(() => null);
        const online = (data && typeof data.online === 'number' && data.online >= 0) ? Math.floor(data.online) : 0;
        players.textContent = i18n.t('menu.online', { online: online, max: server.max_players || 0 });
    } catch (err) {
        players.textContent = i18n.t('menu.online', { online: 0, max: server.max_players || 0 });
    }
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

        let gameUrl;
        if (server.mode === 'public' && server.domain) {
            gameUrl = 'https://' + server.domain + '/index.html?code=' + encodeURIComponent(data.code);
        } else {
            const port = server.port ? ':' + server.port : '';
            gameUrl = window.location.protocol + '//' + (server.host || window.location.hostname) + port + '/index.html?code=' + encodeURIComponent(data.code);
        }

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
    modeBadge.textContent = server.mode === 'local' ? i18n.t('menu.mode_local') : i18n.t('menu.mode_public');
    meta.appendChild(modeBadge);

    const address = document.createElement('span');
    if (server.mode === 'public' && server.domain) {
        address.textContent = server.domain;
    } else {
        address.textContent = (server.host || '') + ':' + (server.port || '');
    }
    meta.appendChild(address);

    const players = document.createElement('span');
    players.textContent = i18n.t('menu.online', { online: 0, max: server.max_players || 0 });
    meta.appendChild(players);

    info.appendChild(name);
    info.appendChild(meta);

    const actions = document.createElement('div');
    actions.className = 'server-actions';

    const isPremiumServer = server.is_premium === true;
    const isPremiumUser = !!(currentUser && currentUser.is_premium);

    if (isPremiumServer) card.classList.add('premium');

    const statusBadge = document.createElement('span');
    actions.appendChild(statusBadge);

    const playBtn = document.createElement('button');
    playBtn.className = 'btn play-btn';
    playBtn.textContent = i18n.t('menu.play');
    playBtn.addEventListener('click', () => connectToServer(server, playBtn));
    actions.appendChild(playBtn);

    card.appendChild(info);
    card.appendChild(actions);

    checkServerHealth(server).then((alive) => {
        if (alive) {
            statusBadge.className = 'badge local';
            statusBadge.textContent = i18n.t('menu.status_online');
            playBtn.classList.remove('offline');
        } else {
            statusBadge.className = 'badge offline';
            statusBadge.textContent = i18n.t('menu.status_offline');
            playBtn.classList.add('offline');
        }

        if (alive) loadServerOnline(server, players);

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

        if (!response.ok) throw new Error('HTTP ' + response.status);

        const user = await response.json();
        currentUser = user;

        if (user.is_guest) {
            document.querySelector('.profile-card').classList.add('hidden');
            return user;
        }

        document.getElementById('profileUsername').textContent = user.username || '-';
        document.getElementById('profileAvatar').textContent = ((user.username || '?').trim().charAt(0).toUpperCase()) || '?';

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
        if (!response.ok) throw new Error('HTTP ' + response.status);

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
        for (const server of servers) serverList.appendChild(createServerCard(server));
    } catch (err) {
        console.error('[menu] loadServers error:', err);
        serverList.innerHTML = '';
        serverCount.textContent = '0';
        showMessage(i18n.t('menu.err_list'), 'error');
    }
}

function openTelegramModal() {
    document.getElementById('inputChatId').value = (currentUser && currentUser.tg_chat_id) ? currentUser.tg_chat_id : '';
    document.getElementById('inputTelegram').value = (currentUser && currentUser.telegram) ? currentUser.telegram : '';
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

    const chatIdStr = document.getElementById('inputChatId').value.trim();
    const username = document.getElementById('inputTelegram').value.trim();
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
            body: JSON.stringify({ telegram, tg_chat_id })
        });

        if (response.ok) {
            const data = await response.json();
            if (data.user) currentUser = data.user;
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

document.getElementById('logoutBtn').addEventListener('click', async function (e) {
    e.preventDefault();
    const token = getToken();
    if (token) {
        try {
            const controller = new AbortController();
            const timer = setTimeout(() => controller.abort(), 3000);
            await fetch(API_BASE + '/user/logout', {
                method: 'POST',
                headers: { 'Authorization': 'Bearer ' + token },
                signal: controller.signal
            });
            clearTimeout(timer);
        } catch (err) {
            console.error('[menu] logout error:', err);
        }
    }
    localStorage.removeItem(KEY_TOKEN);
    localStorage.removeItem(KEY_USERNAME);
    sessionStorage.removeItem(KEY_TOKEN);
    sessionStorage.removeItem(KEY_USERNAME);
    window.location.href = 'index.html';
});

document.getElementById('refreshBtn').addEventListener('click', loadServers);
document.getElementById('telegramGroup').addEventListener('click', openTelegramModal);
document.getElementById('chatIdGroup').addEventListener('click', openTelegramModal);
document.getElementById('saveTelegramBtn').addEventListener('click', saveTelegramData);
document.getElementById('cancelTelegramBtn').addEventListener('click', closeTelegramModal);
document.getElementById('telegramModal').addEventListener('click', function (e) {
    if (e.target === this) closeTelegramModal();
});

(async function init() {
    const user = await loadProfile();
    if (user === null && !getToken()) return;
    loadServers();
})();