// client/js/pages/login.js
const API = "/auth/login";

const KEY_TOKEN = 'authToken';
const KEY_USERNAME = 'username';
const KEY_LOGIN = 'saved_login';
const KEY_ADMIN = 'adminMasterKey';

function getAdminKey() {
    try {
        return (localStorage.getItem(KEY_ADMIN) || '').trim();
    } catch (err) {
        console.error('[main/client/js/pages/login.js] Error:', err);
        return '';
    }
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
        console.error('[main/client/js/pages/login.js] Error:', err);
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

        const payload = { identifier: nickname, password };
        if (adminKey) payload.admin_key = adminKey;

        const response = await fetch(API, {
            method: 'POST',
            headers,
            body: JSON.stringify(payload)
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

        if (adminKey && data && data.is_admin) {
            try {
                await fetch('/auth/admin/key', {
                    method: 'POST',
                    headers: {
                        'Content-Type': 'application/json',
                        'Authorization': 'Bearer ' + token
                    },
                    body: JSON.stringify({ admin_key: adminKey })
                });
            } catch (err) {
                console.error('[login] admin key fetch error:', err);
            }
        }

        showMessage(
            (data && data.code) ? i18n.t(data.code, { name: nickname }) : i18n.t('login.done'),
            'success'
        );

        const target = (adminKey && data && data.is_admin) ? 'admin.html' : 'menu.html';

        setTimeout(() => {
            window.location.href = target;
        }, 1000);
    } catch (err) {
        console.error('[login] fetch error:', err);
        showMessage(i18n.t('login.err_no_connection'), 'error');
        setLoading(false);
    }
});

const resetModal = document.getElementById('resetModal');
const resetMessageContainer = document.getElementById('resetMessageContainer');
const resetStepRequest = document.getElementById('resetStepRequest');
const resetStepCode = document.getElementById('resetStepCode');
const resetStepPassword = document.getElementById('resetStepPassword');
const resetNicknameInput = document.getElementById('resetNickname');
const resetCodeInput = document.getElementById('resetCode');
const resetPasswordInput = document.getElementById('resetPassword');
const resetPasswordConfirmInput = document.getElementById('resetPasswordConfirm');
const resetSendBtn = document.getElementById('resetSendBtn');
const resetVerifyBtn = document.getElementById('resetVerifyBtn');
const resetApplyBtn = document.getElementById('resetApplyBtn');
const resetCaptchaRoot = document.getElementById('resetCaptchaRoot');

const RESET_API = '/auth/password/reset';
const RESET_CAPTCHA_ERRORS = { 'captcha.required': true, 'captcha.invalid': true };
const RESET_RESTART_CODES = { 'email.code_expired': true, 'email.ticket_invalid': true };

let resetCaptcha = null;
let resetTicket = '';

function showResetMessage(text, type) {
    resetMessageContainer.innerHTML = '';
    const message = document.createElement('div');
    message.className = 'message ' + type;
    message.textContent = text;
    resetMessageContainer.appendChild(message);
}

function clearResetMessage() {
    resetMessageContainer.innerHTML = '';
}

function setResetStep(step) {
    resetStepRequest.classList.toggle('hidden', step !== 'request');
    resetStepCode.classList.toggle('hidden', step !== 'code');
    resetStepPassword.classList.toggle('hidden', step !== 'password');
}

function setResetLoading(button, isLoading, loadingKey, idleKey) {
    button.disabled = isLoading;
    button.textContent = isLoading ? i18n.t(loadingKey) : i18n.t(idleKey);
}

async function mountResetCaptcha() {
    if (!resetCaptcha) {
        resetCaptcha = await CaptchaWidget.mount(resetCaptchaRoot, true).catch(() => null);
    }
    return resetCaptcha;
}

async function prepareResetCaptcha() {
    const widget = await mountResetCaptcha();
    if (!widget) return null;
    return widget.prepare();
}

async function refreshResetCaptcha() {
    if (!resetCaptcha) {
        await mountResetCaptcha();
        return;
    }
    await resetCaptcha.reset();
}

function openResetModal() {
    resetNicknameInput.value = nicknameInput.value.trim();
    resetCodeInput.value = '';
    resetPasswordInput.value = '';
    resetPasswordConfirmInput.value = '';
    resetTicket = '';
    clearResetMessage();
    setResetStep('request');
    setResetLoading(resetApplyBtn, false, 'login.reset_apply_loading', 'login.reset_apply');
    setResetLoading(resetVerifyBtn, false, 'login.reset_verify_loading', 'login.reset_verify');
    resetApplyBtn.textContent = i18n.t('login.reset_apply');
    resetModal.classList.remove('hidden');
    resetNicknameInput.focus();
    refreshResetCaptcha();
}

function closeResetModal() {
    resetModal.classList.add('hidden');
    clearResetMessage();
}

async function requestResetCode() {
    const nickname = resetNicknameInput.value.trim();

    if (nickname.length < 3) {
        showResetMessage(i18n.t('login.reset_err_nick'), 'error');
        return;
    }

    setResetLoading(resetSendBtn, true, 'login.reset_submit_loading', 'login.reset_submit');

    let captchaData = null;

    try {
        captchaData = await prepareResetCaptcha();
    } catch (err) {
        console.error('[main/client/js/pages/login.js] Error:', err);
        showResetMessage(err.message, 'error');
        setResetLoading(resetSendBtn, false, 'login.reset_submit_loading', 'login.reset_submit');
        return;
    }

    try {
        const headers = { 'Content-Type': 'application/json' };
        if (captchaData) {
            headers['X-Captcha-Token'] = captchaData.token;
            headers['X-Captcha-Signature'] = captchaData.accessSignature;
        }

        const response = await fetch(RESET_API + '/request', {
            method: 'POST',
            headers,
            body: JSON.stringify({ identifier: nickname })
        });

        const data = await response.json().catch(() => null);
        const code = (data && data.code) ? data.code : '';

        if (!response.ok) {
            if (RESET_CAPTCHA_ERRORS[code]) {
                resetCaptcha = await CaptchaWidget.ensure(resetCaptchaRoot).catch(() => null);
                if (resetCaptcha) resetCaptcha.reset();
            }
            showResetMessage(code ? i18n.t(code) : i18n.t('login.err_server', { status: response.status }), 'error');
            setResetLoading(resetSendBtn, false, 'login.reset_submit_loading', 'login.reset_submit');
            return;
        }

        showResetMessage(i18n.t('login.reset_sent'), 'success');
        setResetStep('code');
        resetCodeInput.focus();
        refreshResetCaptcha();
        setResetLoading(resetSendBtn, false, 'login.reset_submit_loading', 'login.reset_submit');
    } catch (err) {
        console.error('[login] reset request error:', err);
        showResetMessage(i18n.t('login.err_no_connection'), 'error');
        setResetLoading(resetSendBtn, false, 'login.reset_submit_loading', 'login.reset_submit');
    }
}

async function verifyResetCode() {
    const nickname = resetNicknameInput.value.trim();
    const code = resetCodeInput.value.trim();

    if (!code) {
        showResetMessage(i18n.t('login.reset_err_code'), 'error');
        return;
    }

    setResetLoading(resetVerifyBtn, true, 'login.reset_verify_loading', 'login.reset_verify');

    try {
        const response = await fetch(RESET_API + '/verify', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ identifier: nickname, code })
        });

        const data = await response.json().catch(() => null);
        const resultCode = (data && data.code) ? data.code : '';

        if (!response.ok || !data || !data.ticket) {
            if (RESET_RESTART_CODES[resultCode]) {
                setResetStep('request');
            }
            showResetMessage(resultCode ? i18n.t(resultCode) : i18n.t('login.err_server', { status: response.status }), 'error');
            setResetLoading(resetVerifyBtn, false, 'login.reset_verify_loading', 'login.reset_verify');
            return;
        }

        resetTicket = data.ticket;
        clearResetMessage();
        setResetStep('password');
        resetPasswordInput.focus();
        setResetLoading(resetVerifyBtn, false, 'login.reset_verify_loading', 'login.reset_verify');
    } catch (err) {
        console.error('[login] reset verify error:', err);
        showResetMessage(i18n.t('login.err_no_connection'), 'error');
        setResetLoading(resetVerifyBtn, false, 'login.reset_verify_loading', 'login.reset_verify');
    }
}

async function applyResetPassword() {
    if (!resetTicket) {
        closeResetModal();
        return;
    }

    const password = resetPasswordInput.value;
    const confirmation = resetPasswordConfirmInput.value;

    if (password.length < 8) {
        showResetMessage(i18n.t('login.reset_err_pass_short'), 'error');
        return;
    }

    if (password.length > 50) {
        showResetMessage(i18n.t('login.reset_err_pass_long'), 'error');
        return;
    }

    if (password !== confirmation) {
        showResetMessage(i18n.t('login.reset_err_mismatch'), 'error');
        return;
    }

    setResetLoading(resetApplyBtn, true, 'login.reset_apply_loading', 'login.reset_apply');

    try {
        const response = await fetch(RESET_API + '/confirm', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ ticket: resetTicket, password })
        });

        const data = await response.json().catch(() => null);
        const resultCode = (data && data.code) ? data.code : '';

        if (!response.ok) {
            if (resultCode === 'email.ticket_invalid') {
                resetTicket = '';
                setResetStep('request');
            }
            showResetMessage(resultCode ? i18n.t(resultCode) : i18n.t('login.err_server', { status: response.status }), 'error');
            setResetLoading(resetApplyBtn, false, 'login.reset_apply_loading', 'login.reset_apply');
            return;
        }

        resetTicket = '';
        passwordInput.value = '';
        setResetLoading(resetApplyBtn, false, 'login.reset_apply_loading', 'login.reset_apply');
        showResetMessage(i18n.t('login.reset_done'), 'success');
        resetApplyBtn.textContent = i18n.t('login.reset_close');
    } catch (err) {
        console.error('[login] reset confirm error:', err);
        showResetMessage(i18n.t('login.err_no_connection'), 'error');
        setResetLoading(resetApplyBtn, false, 'login.reset_apply_loading', 'login.reset_apply');
    }
}

document.getElementById('forgotPassword').addEventListener('click', function (e) {
    e.preventDefault();
    openResetModal();
});

resetSendBtn.addEventListener('click', requestResetCode);
resetVerifyBtn.addEventListener('click', verifyResetCode);
resetApplyBtn.addEventListener('click', applyResetPassword);
document.getElementById('resetCancelBtn').addEventListener('click', closeResetModal);
document.getElementById('resetCloseBtn').addEventListener('click', closeResetModal);
resetModal.addEventListener('click', function (e) {
    if (e.target === this) closeResetModal();
});
resetCodeInput.addEventListener('keydown', function (e) {
    if (e.key === 'Enter') {
        e.preventDefault();
        verifyResetCode();
    }
});
resetNicknameInput.addEventListener('keydown', function (e) {
    if (e.key === 'Enter') {
        e.preventDefault();
        requestResetCode();
    }
});