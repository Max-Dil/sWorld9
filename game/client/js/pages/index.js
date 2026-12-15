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
    if (window.sworldAudio) window.sworldAudio.playSfx('sfx_error');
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
    document.getElementById('profileAccount').textContent = (user && user.is_guest) ? i18n.t('auth.guest')
        : (user && user.is_premium) ? i18n.t('auth.premium') : i18n.t('auth.basic');
}

async function readJson(response) {
    try {
        return await response.json();
    } catch (err) {
        console.error('[game/client/js/pages/index.js] Error:', err);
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
            window.location.replace('game.html');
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
            window.location.replace('game.html');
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

document.getElementById('homeLink').addEventListener('pointerenter', function () {
    if (window.sworldAudio) window.sworldAudio.playSfx('sfx_select');
});

document.getElementById('menuLink').addEventListener('pointerenter', function () {
    if (window.sworldAudio) window.sworldAudio.playSfx('sfx_select');
});

(function init() {
    const code = getQueryParam('code');

    if (code) {
        authenticateWithCode(code);
    } else {
        restoreSession();
    }
})();