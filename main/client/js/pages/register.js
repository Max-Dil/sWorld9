// client/js/pages/register.js
const API = "/auth/register";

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

const form = document.getElementById('registerForm');
const submitBtn = document.getElementById('submitBtn');
const messageContainer = document.getElementById('messageContainer');
const captchaRoot = document.getElementById('captchaRoot');
const ageConfirm = document.getElementById('ageConfirm');
const telemetryInput = document.getElementById('agreeTelemetry');
let captcha = null;

function captchaOptions() {
    return { telemetry: !!(telemetryInput && telemetryInput.checked) };
}

CaptchaWidget.mount(captchaRoot, true, captchaOptions()).then(widget => {
    captcha = widget;
}).catch(() => {});

if (telemetryInput) {
    telemetryInput.addEventListener('change', function () {
        CaptchaWidget.mount(captchaRoot, true, captchaOptions()).then(widget => {
            captcha = widget;
        }).catch(() => {});
    });
}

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

    if (type === 'error') {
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
    submitBtn.textContent = isLoading ? i18n.t('register.submit_loading') : i18n.t('register.submit');
}

function validateForm(nickname, password, confirm, agreeTerms, ageConfirmed, captchaTelemetry) {
    if (!/^[a-zA-Z0-9_]+$/.test(nickname)) {
        showMessage(i18n.t('register.err_nick_format'), 'error');
        return false;
    }
    if (nickname.length < 3 || nickname.length > 20) {
        showMessage(i18n.t('register.err_nick_length'), 'error');
        return false;
    }
    if (password.length < 8) {
        showMessage(i18n.t('register.err_pass_short'), 'error');
        return false;
    }
    if (password.length > 50) {
        showMessage(i18n.t('register.err_pass_long'), 'error');
        return false;
    }
    if (password !== confirm) {
        showMessage(i18n.t('register.err_mismatch'), 'error');
        return false;
    }
    if (!ageConfirmed) {
        showMessage(i18n.t('register.err_age_confirm'), 'error');
        return false;
    }
    if (!agreeTerms) {
        showMessage(i18n.t('register.err_terms'), 'error');
        return false;
    }
    if (!captchaTelemetry) {
        showMessage(i18n.t('consent.telemetry_required'), 'error');
        return false;
    }
    return true;
}

const USERNAME_KEY = 'username';
const GUEST_USERNAME = 'Guest';
const IDB_NAME = 'sworld';
const IDB_STORE = 'account';

function idbOpen() {
    return new Promise((resolve, reject) => {
        const request = indexedDB.open(IDB_NAME, 1);
        request.onupgradeneeded = () => {
            const db = request.result;
            if (!db.objectStoreNames.contains(IDB_STORE)) db.createObjectStore(IDB_STORE);
        };
        request.onsuccess = () => resolve(request.result);
        request.onerror = () => reject(request.error);
    });
}

function idbGetUsername() {
    return idbOpen().then(db => new Promise((resolve, reject) => {
        const request = db.transaction(IDB_STORE, 'readonly').objectStore(IDB_STORE).get(USERNAME_KEY);
        request.onsuccess = () => resolve(request.result);
        request.onerror = () => reject(request.error);
    }));
}

function idbSetUsername(value) {
    return idbOpen().then(db => new Promise((resolve, reject) => {
        const request = db.transaction(IDB_STORE, 'readwrite').objectStore(IDB_STORE).put(value, USERNAME_KEY);
        request.onsuccess = () => resolve();
        request.onerror = () => reject(request.error);
    }));
}

function localStorageUsername() {
    try {
        return localStorage.getItem(USERNAME_KEY);
    } catch (err) {
        console.error('[main/client/js/pages/register.js] Error:', err);
        return null;
    }
}

function sessionStorageUsername() {
    try {
        return sessionStorage.getItem(USERNAME_KEY);
    } catch (err) {
        console.error('[main/client/js/pages/register.js] Error:', err);
        return null;
    }
}

async function getStoredUsername() {
    const local = localStorageUsername();
    if (local === GUEST_USERNAME) {
        try {
            localStorage.removeItem(USERNAME_KEY);
        } catch (err) { }
    } else if (local) {
        return local;
    }
    const session = sessionStorageUsername();
    if (session === GUEST_USERNAME) {
        try {
            sessionStorage.removeItem(USERNAME_KEY);
        } catch (err) { }
    } else if (session) {
        return session;
    }
    const stored = await idbGetUsername();
    if (stored === GUEST_USERNAME) return null;
    return stored || null;
}

function saveUsername(value) {
    try {
        localStorage.setItem(USERNAME_KEY, value);
    } catch (err) { }
    try {
        sessionStorage.setItem(USERNAME_KEY, value);
    } catch (err) { }
    idbSetUsername(value).catch(() => { });
}

form.addEventListener('submit', async function (e) {
    e.preventDefault();

    const nickname = document.getElementById('nickname').value.trim();
    const password = document.getElementById('password').value;
    const confirm = document.getElementById('confirm-password').value;
    const agreeTerms = document.getElementById('agreeTerms').checked;
    const ageConfirmed = !!(ageConfirm && ageConfirm.checked);
    const captchaTelemetry = !!(telemetryInput && telemetryInput.checked);

    messageContainer.innerHTML = '';

    if (!validateForm(nickname, password, confirm, agreeTerms, ageConfirmed, captchaTelemetry)) return;

    let storedUsername = null;
    try {
        storedUsername = await getStoredUsername();
    } catch (err) { }

    if (storedUsername && storedUsername !== nickname) {
        showMessage(i18n.t('register.err_account_exists', { nickname: storedUsername }), 'error');
        return;
    }

    setLoading(true);

    let captchaData = null;

    try {
        captchaData = await prepareCaptchaData();
    } catch (err) {
        console.error('[main/client/js/pages/register.js] Error:', err);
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
            body: JSON.stringify({
                username: nickname,
                password,
                age_confirmed: ageConfirmed,
                captcha_telemetry: captchaTelemetry
            })
        });

        const data = await response.json().catch(() => null);

        if (!response.ok) {
            const code = (data && data.code) ? data.code : '';
            if (code === 'captcha.required' || code === 'captcha.invalid') {
                captcha = await CaptchaWidget.ensure(captchaRoot, captchaOptions()).catch(() => null);
                if (captcha) captcha.reset();
            }
            showMessage(code ? i18n.t(code) : i18n.t('register.err_server', { status: response.status }), 'error');
            setLoading(false);
            return;
        }

        showMessage(i18n.t('register.done'), 'success');
        saveUsername(nickname);
        form.reset();
        setLoading(false);

        setTimeout(() => {
            window.location.href = 'login.html';
        }, 3000);
    } catch (err) {
        console.error('[main/client/js/pages/register.js] Error:', err);
        showMessage(i18n.t('register.err_no_connection'), 'error');
        setLoading(false);
    }
});

document.getElementById('nickname').addEventListener('input', function (e) {
    if (/^[a-zA-Z0-9_]*$/.test(e.target.value)) {
        e.target.classList.remove('error');
    } else {
        e.target.classList.add('error');
    }
});

document.getElementById('password').addEventListener('input', function (e) {
    const password = e.target.value;
    if (password.length > 0 && password.length < 8) {
        e.target.classList.add('error');
    } else {
        e.target.classList.remove('error');
    }
});