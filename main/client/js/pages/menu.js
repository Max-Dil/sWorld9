// client/js/pages/menu.js
const API_BASE = "";

const KEY_TOKEN = 'authToken';
const KEY_USERNAME = 'username';

function getToken() {
    return localStorage.getItem(KEY_TOKEN) || sessionStorage.getItem(KEY_TOKEN);
}

function clearSession() {
    localStorage.removeItem(KEY_TOKEN);
    localStorage.removeItem(KEY_USERNAME);
    sessionStorage.removeItem(KEY_TOKEN);
    sessionStorage.removeItem(KEY_USERNAME);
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

const profileEmail = document.getElementById('profileEmail');
const emailRevealBtn = document.getElementById('emailRevealBtn');
const emailHideBtn = document.getElementById('emailHideBtn');
const emailBindBtn = document.getElementById('emailBindBtn');
const emailModal = document.getElementById('emailModal');
const emailModalMessage = document.getElementById('emailModalMessage');
const emailStepRequest = document.getElementById('emailStepRequest');
const emailStepCode = document.getElementById('emailStepCode');
const inputEmail = document.getElementById('inputEmail');
const inputEmailCode = document.getElementById('inputEmailCode');
const emailSendBtn = document.getElementById('emailSendBtn');
const emailConfirmBtn = document.getElementById('emailConfirmBtn');
const emailCaptchaRoot = document.getElementById('emailCaptchaRoot');

const EMAIL_API = '/user/email';
const EMAIL_CAPTCHA_ERRORS = { 'captcha.required': true, 'captcha.invalid': true };
const RESUME_API = '/server/resume';

const resumeModal = document.getElementById('resumeModal');
const resumeText = document.getElementById('resumeText');
const resumeContinueBtn = document.getElementById('resumeContinueBtn');
const resumeCancelBtn = document.getElementById('resumeCancelBtn');

let currentUser = null;
let emailCaptcha = null;
let resumeServer = null;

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
        console.error('[main/client/js/pages/menu.js] Error:', err);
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
        console.error('[main/client/js/pages/menu.js] Error:', err);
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
        const response = await fetch(API_BASE + '/server/connect?server_id=' + encodeURIComponent(server.id), {
            headers: { 'Authorization': 'Bearer ' + token }
        });

        if (response.status === 401) {
            clearSession();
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

async function checkResume() {
    const token = getToken();

    if (!token || !resumeModal || !resumeText) return;

    try {
        const response = await fetch(API_BASE + RESUME_API, {
            headers: { 'Authorization': 'Bearer ' + token },
            cache: 'no-store'
        });

        if (response.status === 401) {
            clearSession();
            window.location.href = 'login.html';
            return;
        }

        if (!response.ok) return;

        const data = await response.json().catch(() => null);
        const server = data && data.server;

        if (!server || typeof server.id !== 'number') return;

        resumeServer = server;
        resumeText.textContent = i18n.t('menu.resume_text', {
            server: server.name || i18n.t('menu.unnamed')
        });
        resumeModal.classList.remove('hidden');
    } catch (err) {
        console.error('[menu] checkResume error:', err);
    }
}

function closeResumeModal() {
    resumeServer = null;
    resumeModal.classList.add('hidden');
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

function showEmailModalMessage(text, type) {
    emailModalMessage.innerHTML = '';
    const message = document.createElement('div');
    message.className = 'message ' + type;
    message.textContent = text;
    emailModalMessage.appendChild(message);
}

function clearEmailModalMessage() {
    emailModalMessage.innerHTML = '';
}

function setEmailStep(step) {
    emailStepRequest.classList.toggle('hidden', step !== 'request');
    emailStepCode.classList.toggle('hidden', step !== 'code');
}

function setEmailLoading(button, isLoading, loadingKey, idleKey) {
    button.disabled = isLoading;
    button.textContent = isLoading ? i18n.t(loadingKey) : i18n.t(idleKey);
}

function renderEmail(masked) {
    if (masked) {
        profileEmail.textContent = masked;
        emailRevealBtn.classList.remove('hidden');
        emailHideBtn.classList.add('hidden');
        emailBindBtn.textContent = i18n.t('menu.email_change');
    } else {
        profileEmail.textContent = i18n.t('menu.not_set');
        emailRevealBtn.classList.add('hidden');
        emailHideBtn.classList.add('hidden');
        emailBindBtn.textContent = i18n.t('menu.email_bind');
    }
}

async function revealEmail() {
    const token = getToken();
    if (!token) {
        window.location.href = 'login.html';
        return;
    }

    emailRevealBtn.disabled = true;

    try {
        const response = await fetch(API_BASE + EMAIL_API, {
            headers: { 'Authorization': 'Bearer ' + token }
        });

        if (response.status === 401) {
            clearSession();
            window.location.href = 'login.html';
            return;
        }

        const data = await response.json().catch(() => null);

        if (!response.ok || !data || !data.email) {
            showMessage(i18n.t('menu.email_reveal_failed'), 'error');
            return;
        }

        profileEmail.textContent = data.email;
        emailRevealBtn.classList.add('hidden');
        emailHideBtn.classList.remove('hidden');
    } catch (err) {
        console.error('[menu] revealEmail error:', err);
        showMessage(i18n.t('menu.err_no_connection'), 'error');
    } finally {
        emailRevealBtn.disabled = false;
    }
}

function hideEmail() {
    if (!currentUser || !currentUser.email) {
        renderEmail(null);
        return;
    }
    profileEmail.textContent = currentUser.email;
    emailHideBtn.classList.add('hidden');
    emailRevealBtn.classList.remove('hidden');
}

async function mountEmailCaptcha() {
    if (!emailCaptcha) {
        emailCaptcha = await CaptchaWidget.mount(emailCaptchaRoot, true).catch(() => null);
    }
    return emailCaptcha;
}

async function prepareEmailCaptcha() {
    const widget = await mountEmailCaptcha();
    if (!widget) return null;
    return widget.prepare();
}

async function refreshEmailCaptcha() {
    if (!emailCaptcha) {
        await mountEmailCaptcha();
        return;
    }
    await emailCaptcha.reset();
}

function openEmailModal() {
    inputEmail.value = '';
    inputEmailCode.value = '';
    clearEmailModalMessage();
    setEmailStep('request');
    setEmailLoading(emailConfirmBtn, false, 'menu.email_confirm_loading', 'menu.email_confirm');
    emailModal.classList.remove('hidden');
    inputEmail.focus();
    refreshEmailCaptcha();
}

function closeEmailModal() {
    emailModal.classList.add('hidden');
    clearEmailModalMessage();
}

async function sendEmailCode() {
    const token = getToken();
    if (!token) {
        window.location.href = 'login.html';
        return;
    }

    const email = inputEmail.value.trim();

    if (!email || email.indexOf('@') < 1) {
        showEmailModalMessage(i18n.t('menu.email_err_invalid'), 'error');
        return;
    }

    setEmailLoading(emailSendBtn, true, 'menu.email_send_code_loading', 'menu.email_send_code');

    let captchaData = null;

    try {
        captchaData = await prepareEmailCaptcha();
    } catch (err) {
        console.error('[main/client/js/pages/menu.js] Error:', err);
        showEmailModalMessage(err.message, 'error');
        setEmailLoading(emailSendBtn, false, 'menu.email_send_code_loading', 'menu.email_send_code');
        return;
    }

    try {
        const headers = {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ' + token
        };

        if (captchaData) {
            headers['X-Captcha-Token'] = captchaData.token;
            headers['X-Captcha-Signature'] = captchaData.accessSignature;
        }

        const response = await fetch(API_BASE + EMAIL_API + '/bind', {
            method: 'POST',
            headers,
            body: JSON.stringify({ email })
        });

        if (response.status === 401) {
            clearSession();
            window.location.href = 'login.html';
            return;
        }

        const data = await response.json().catch(() => null);
        const code = (data && data.code) ? data.code : '';

        if (!response.ok) {
            if (EMAIL_CAPTCHA_ERRORS[code]) {
                emailCaptcha = await CaptchaWidget.ensure(emailCaptchaRoot).catch(() => null);
                if (emailCaptcha) emailCaptcha.reset();
            }
            showEmailModalMessage(code ? i18n.t(code) : i18n.t('menu.err_save'), 'error');
            setEmailLoading(emailSendBtn, false, 'menu.email_send_code_loading', 'menu.email_send_code');
            return;
        }

        showEmailModalMessage(i18n.t('menu.email_code_sent'), 'success');
        setEmailStep('code');
        inputEmailCode.focus();
        refreshEmailCaptcha();
        setEmailLoading(emailSendBtn, false, 'menu.email_send_code_loading', 'menu.email_send_code');
    } catch (err) {
        console.error('[menu] sendEmailCode error:', err);
        showEmailModalMessage(i18n.t('menu.err_no_connection'), 'error');
        setEmailLoading(emailSendBtn, false, 'menu.email_send_code_loading', 'menu.email_send_code');
    }
}

async function confirmEmailCode() {
    const token = getToken();
    if (!token) {
        window.location.href = 'login.html';
        return;
    }

    const code = inputEmailCode.value.trim();

    if (!/^\d{6}$/.test(code)) {
        showEmailModalMessage(i18n.t('menu.email_err_code'), 'error');
        return;
    }

    setEmailLoading(emailConfirmBtn, true, 'menu.email_confirm_loading', 'menu.email_confirm');

    try {
        const response = await fetch(API_BASE + EMAIL_API + '/bind/confirm', {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer ' + token
            },
            body: JSON.stringify({ code })
        });

        if (response.status === 401) {
            clearSession();
            window.location.href = 'login.html';
            return;
        }

        const data = await response.json().catch(() => null);
        const resultCode = (data && data.code) ? data.code : '';

        if (!response.ok) {
            showEmailModalMessage(resultCode ? i18n.t(resultCode) : i18n.t('menu.err_save'), 'error');
            setEmailLoading(emailConfirmBtn, false, 'menu.email_confirm_loading', 'menu.email_confirm');
            return;
        }

        if (currentUser && data && data.email) currentUser.email = data.email;
        closeEmailModal();
        renderEmail(currentUser ? currentUser.email : null);
        showMessage(i18n.t('menu.email_bound'), 'success');
        setEmailLoading(emailConfirmBtn, false, 'menu.email_confirm_loading', 'menu.email_confirm');
    } catch (err) {
        console.error('[menu] confirmEmailCode error:', err);
        showEmailModalMessage(i18n.t('menu.err_no_connection'), 'error');
        setEmailLoading(emailConfirmBtn, false, 'menu.email_confirm_loading', 'menu.email_confirm');
    }
}

function formatDate(seconds) {
    const value = Number(seconds);
    if (!Number.isFinite(value) || value <= 0) return '';
    return new Date(value * 1000).toLocaleDateString();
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
            clearSession();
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
            const until = formatDate(user.premium_until);
            premiumEl.textContent = until ? i18n.t('menu.premium_until', { date: until }) : i18n.t('menu.premium');
            premiumEl.className = 'profile-status premium';
        } else {
            premiumEl.textContent = i18n.t('menu.basic');
            premiumEl.className = 'profile-status';
        }

        document.getElementById('profileTelegram').textContent = user.telegram || i18n.t('menu.not_set');
        document.getElementById('profileChatId').textContent = user.tg_chat_id || i18n.t('menu.not_set');
        renderEmail(user.email || null);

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
            clearSession();
            window.location.href = 'login.html';
        } else {
            const data = await response.json().catch(() => ({}));
            showMessage((data && data.code) ? i18n.t(data.code) : i18n.t('menu.err_save'), 'error');
        }
    } catch (err) {
        console.error('[main/client/js/pages/menu.js] Error:', err);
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
    clearSession();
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

if (resumeContinueBtn) {
    resumeContinueBtn.addEventListener('click', function () {
        if (!resumeServer) return;
        const server = resumeServer;
        closeResumeModal();
        connectToServer(server, null);
    });
}

if (resumeCancelBtn) {
    resumeCancelBtn.addEventListener('click', closeResumeModal);
}

if (resumeModal) {
    resumeModal.addEventListener('click', function (e) {
        if (e.target === resumeModal) closeResumeModal();
    });
}

emailRevealBtn.addEventListener('click', revealEmail);
emailHideBtn.addEventListener('click', hideEmail);
emailBindBtn.addEventListener('click', openEmailModal);
emailSendBtn.addEventListener('click', sendEmailCode);
emailConfirmBtn.addEventListener('click', confirmEmailCode);
document.getElementById('emailCancelBtn').addEventListener('click', closeEmailModal);
document.getElementById('emailCloseBtn').addEventListener('click', closeEmailModal);
emailModal.addEventListener('click', function (e) {
    if (e.target === this) closeEmailModal();
});
inputEmailCode.addEventListener('keydown', function (e) {
    if (e.key === 'Enter') {
        e.preventDefault();
        confirmEmailCode();
    }
});

const consentModal = document.getElementById('consentModal');
const consentAcceptBtn = document.getElementById('consentAcceptBtn');
const consentMessage = document.getElementById('consentMessage');

function hideConsentModal() {
    if (consentModal) consentModal.classList.add('hidden');
}

async function checkConsent() {
    const token = getToken();
    if (!token || !consentModal) return;

    try {
        const response = await fetch(API_BASE + '/consent/status', {
            headers: { 'Authorization': 'Bearer ' + token }
        });
        if (!response.ok) return;
        const data = await response.json().catch(() => null);
        if (data && data.required) consentModal.classList.remove('hidden');
    } catch (err) { }
}

if (consentAcceptBtn) {
    consentAcceptBtn.addEventListener('click', async function () {
        const token = getToken();
        if (!token) return;

        consentAcceptBtn.disabled = true;

        try {
            const response = await fetch(API_BASE + '/consent/accept', {
                method: 'POST',
                headers: {
                    'Content-Type': 'application/json',
                    'Authorization': 'Bearer ' + token
                },
                body: JSON.stringify({})
            });

            if (!response.ok) {
                if (consentMessage) {
                    consentMessage.textContent = i18n.t('register.err_server', { status: response.status });
                }
                consentAcceptBtn.disabled = false;
                return;
            }

            hideConsentModal();
        } catch (err) {
            console.error('[main/client/js/pages/menu.js] Error:', err);
            if (consentMessage) consentMessage.textContent = i18n.t('login.err_no_connection');
            consentAcceptBtn.disabled = false;
        }
    });
}

(async function init() {
    await checkConsent();
    const user = await loadProfile();
    if (user === null && !getToken()) return;
    loadServers();
    if (user && !user.is_guest) await checkResume();
})();