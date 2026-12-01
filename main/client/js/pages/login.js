// client/js/pages/login.js
const API = "/auth/login";

const KEY_TOKEN = 'authToken';
const KEY_USERNAME = 'username';
const KEY_LOGIN = 'saved_login';
const KEY_ADMIN_KEY = 'adminKey';
const ADMIN_COOKIE = 'admin_key';

function readCookie(name) {
    const prefix = name + '=';
    const parts = document.cookie.split(';');
    for (let i = 0; i < parts.length; i++) {
        const part = parts[i].trim();
        if (part.indexOf(prefix) !== 0) continue;
        try {
            return decodeURIComponent(part.slice(prefix.length));
        } catch (err) {
            return part.slice(prefix.length);
        }
    }
    return '';
}

function getAdminKey() {
    const key = localStorage.getItem(KEY_ADMIN_KEY) || readCookie(ADMIN_COOKIE) || '';
    return key.trim();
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

const form = document.getElementById('loginForm');
const submitBtn = document.getElementById('submitBtn');
const messageContainer = document.getElementById('messageContainer');
const rememberCheckbox = document.getElementById('remember');
const nicknameInput = document.getElementById('nickname');
const passwordInput = document.getElementById('password');

(function loadSavedLogin() {
    const savedLogin = localStorage.getItem(KEY_LOGIN);
    if (!savedLogin) return;
    nicknameInput.value = savedLogin;
    rememberCheckbox.checked = true;
})();

const captchaRoot = document.getElementById('captchaRoot');
let captcha = null;

CaptchaWidget.mount(captchaRoot).then(widget => {
    captcha = widget;
}).catch(() => {});

async function prepareCaptchaData() {
    if (!captcha) return null;
    return captcha.prepare();
}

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

function setLoading(isLoading) {
    submitBtn.disabled = isLoading;
    submitBtn.textContent = isLoading ? i18n.t('login.submit_loading') : i18n.t('login.submit');
}

function validateForm(nickname, password) {
    if (nickname.length < 3) {
        showMessage(i18n.t('login.err_nick_short'), 'error');
        return false;
    }
    if (nickname.length > 20) {
        showMessage(i18n.t('login.err_nick_long'), 'error');
        return false;
    }
    if (password.length < 8) {
        showMessage(i18n.t('login.err_pass_short'), 'error');
        return false;
    }
    if (password.length > 50) {
        showMessage(i18n.t('login.err_pass_long'), 'error');
        return false;
    }
    return true;
}

function saveSession(token, username, remember) {
    const persistent = remember ? localStorage : sessionStorage;
    const temporary = remember ? sessionStorage : localStorage;

    persistent.setItem(KEY_TOKEN, token);
    persistent.setItem(KEY_USERNAME, username);
    temporary.removeItem(KEY_TOKEN);
    temporary.removeItem(KEY_USERNAME);

    if (remember) {
        localStorage.setItem(KEY_LOGIN, username);
    } else {
        localStorage.removeItem(KEY_LOGIN);
    }
}

form.addEventListener('submit', async function (e) {
    e.preventDefault();

    const nickname = nicknameInput.value.trim();
    const password = passwordInput.value;
    const adminKey = getAdminKey();
    const remember = rememberCheckbox.checked;

    messageContainer.innerHTML = '';

    if (!validateForm(nickname, password)) return;

    setLoading(true);

    let captchaData = null;

    try {
        captchaData = await prepareCaptchaData();
    } catch (err) {
        showMessage(err.message, 'error');
        setLoading(false);
        return;
    }

    try {
        const headers = { 'Content-Type': 'application/json' };
        if (captchaData) {
            headers['X-Captcha-Token'] = captchaData.token;
            headers['X-Captcha-Signature'] = captchaData.accessSignature;
        }

        const response = await fetch(API, {
            method: 'POST',
            headers,
            body: JSON.stringify({ identifier: nickname, password, admin_key: adminKey })
        });

        const data = await response.json().catch(() => null);

        if (!response.ok) {
            const code = (data && data.code) ? data.code : '';
            if (code === 'captcha.required' || code === 'captcha.invalid') {
                captcha = await CaptchaWidget.ensure(captchaRoot).catch(() => null);
                if (captcha) captcha.reset();
            }
            showMessage(code ? i18n.t(code) : i18n.t('login.err_server', { status: response.status }), 'error');
            setLoading(false);
            return;
        }

        const token = data && data.token;
        if (!token) {
            showMessage(i18n.t('login.err_no_token'), 'error');
            setLoading(false);
            return;
        }

        saveSession(token, nickname, remember);

        showMessage(
            (data && data.code) ? i18n.t(data.code, { name: nickname }) : i18n.t('login.done'),
            'success'
        );

        setTimeout(() => {
            window.location.href = 'menu.html';
        }, 1000);
    } catch (err) {
        console.error('[login] fetch error:', err);
        showMessage(i18n.t('login.err_no_connection'), 'error');
        setLoading(false);
    }
});

document.getElementById('forgotPassword').addEventListener('click', function (e) {
    e.preventDefault();
    showMessage(i18n.t('login.err_forgot'), 'error');
});