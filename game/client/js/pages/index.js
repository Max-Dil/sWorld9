// client/js/pages/index.js
const API_BASE = window.location.origin;
const KEY_TOKEN = 'authToken';
const KEY_USERNAME = 'username';

const isLocal = window.location.hostname === 'localhost'
    || window.location.hostname === '127.0.0.1'
    || window.location.hostname === 'test.localhost';

const MAIN_URL = isLocal ? 'http://127.0.0.1:8080' : 'https://nesworld.ru';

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
        'res/images/other/sniper.png',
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

const statusContainer = document.getElementById('statusContainer');
const sessionContainer = document.getElementById('sessionContainer');
const errorContainer = document.getElementById('errorContainer');
const statusMessage = document.getElementById('statusMessage');
const errorMessage = document.getElementById('errorMessage');

function getQueryParam(name) {
    return new URLSearchParams(window.location.search).get(name);
}

function saveSession(token, username) {
    localStorage.setItem(KEY_TOKEN, token);
    localStorage.setItem(KEY_USERNAME, username || i18n.t('auth.player'));
    sessionStorage.removeItem(KEY_TOKEN);
    sessionStorage.removeItem(KEY_USERNAME);
}

function clearSession() {
    localStorage.removeItem(KEY_TOKEN);
    localStorage.removeItem(KEY_USERNAME);
    sessionStorage.removeItem(KEY_TOKEN);
    sessionStorage.removeItem(KEY_USERNAME);
}

function getToken() {
    return localStorage.getItem(KEY_TOKEN) || sessionStorage.getItem(KEY_TOKEN);
}

function updateStatus(message) {
    statusMessage.textContent = message;
}

function showStatus() {
    statusContainer.classList.remove('hidden');
    sessionContainer.classList.add('hidden');
    errorContainer.classList.add('hidden');
}

function showError(message) {
    statusContainer.classList.add('hidden');
    sessionContainer.classList.add('hidden');
    errorContainer.classList.remove('hidden');
    errorMessage.textContent = message;
}

function showSession(user) {
    statusContainer.classList.add('hidden');
    errorContainer.classList.add('hidden');
    sessionContainer.classList.remove('hidden');

    const username = (user && user.username) ? String(user.username) : i18n.t('auth.player');
    const initial = username.trim().charAt(0).toUpperCase() || '?';

    document.getElementById('profileAvatar').textContent = initial;
    document.getElementById('profileUsername').textContent = username;
    document.getElementById('profileMeta').textContent = i18n.t('auth.meta_online');
    document.getElementById('profileAccount').textContent = (user && user.is_premium) ? i18n.t('auth.premium') : i18n.t('auth.basic');
    document.getElementById('profileTelegram').textContent = (user && user.telegram) ? user.telegram : i18n.t('auth.not_set');
}

function redirectToGame() {
    window.location.replace('game.html');
}

async function readJson(response) {
    try {
        return await response.json();
    } catch (err) {
        return null;
    }
}

async function authenticateWithCode(code) {
    showStatus();
    updateStatus(i18n.t('auth.checking_code'));

    try {
        const response = await fetch(API_BASE + '/auth/connect/' + encodeURIComponent(code));
        const data = await readJson(response);

        if (!response.ok) {
            throw new Error((data && data.code) ? i18n.t(data.code) : i18n.t('auth.err_code'));
        }

        if (!data || !data.token || !data.user) {
            throw new Error(i18n.t('auth.err_bad_response'));
        }

        updateStatus(i18n.t('auth.code_ok'));

        saveSession(data.token, data.user.username);
        showSession(data.user);

        setTimeout(() => {
            redirectToGame();
        }, 500);
    } catch (err) {
        console.error('[game/index] authenticateWithCode error:', err);
        showError(err.message || i18n.t('auth.err_generic'));
    }
}

async function restoreSession() {
    const token = getToken();

    if (!token) {
        showError(i18n.t('auth.err_no_code'));
        return;
    }

    showStatus();
    updateStatus(i18n.t('auth.checking_session'));

    try {
        const response = await fetch(API_BASE + '/auth/profile', {
            headers: { 'Authorization': 'Bearer ' + token }
        });
        const data = await readJson(response);

        if (!response.ok) {
            clearSession();
            throw new Error((data && data.code) ? i18n.t(data.code) : i18n.t('auth.err_session'));
        }

        if (!data) {
            throw new Error(i18n.t('auth.err_empty_profile'));
        }

        saveSession(token, data.username);
        showSession(data);

        setTimeout(() => {
            redirectToGame();
        }, 500);
    } catch (err) {
        console.error('[game/index] restoreSession error:', err);
        showError(err.message || i18n.t('auth.err_no_session'));
    }
}

document.getElementById('homeLink').addEventListener('click', function (e) {
    e.preventDefault();
    window.location.href = MAIN_URL;
});

document.getElementById('menuLink').addEventListener('click', function (e) {
    e.preventDefault();
    window.location.href = MAIN_URL + '/menu.html';
});

document.getElementById('errorHomeLink').addEventListener('click', function (e) {
    e.preventDefault();
    window.location.href = MAIN_URL;
});

document.getElementById('retryBtn').addEventListener('click', function () {
    window.location.reload();
});

(function init() {
    const code = getQueryParam('code');

    if (code) {
        authenticateWithCode(code);
    } else {
        restoreSession();
    }
})();