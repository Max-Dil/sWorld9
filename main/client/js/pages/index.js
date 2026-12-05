// client/js/pages/index.js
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
        const count = Math.min(20, Math.floor((w * h) / 38000));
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

const guestBtn = document.getElementById('guestBtn');
const guestModal = document.getElementById('guestModal');
const guestAgeConfirm = document.getElementById('guestAgeConfirm');
const guestContinue = document.getElementById('guestContinue');
const guestCancel = document.getElementById('guestCancel');
const guestError = document.getElementById('guestError');

const closeGuestModal = function () {
    if (guestModal) guestModal.classList.add('hidden');
};

if (guestBtn && guestModal) {
    guestBtn.addEventListener('click', function () {
        if (guestError) guestError.textContent = '';
        if (guestAgeConfirm) guestAgeConfirm.checked = false;
        guestModal.classList.remove('hidden');
        if (guestAgeConfirm) guestAgeConfirm.focus();
    });
}

if (guestCancel) {
    guestCancel.addEventListener('click', closeGuestModal);
}

if (guestModal) {
    guestModal.addEventListener('click', function (e) {
        if (e.target === guestModal) closeGuestModal();
    });
}

if (guestContinue) {
    guestContinue.addEventListener('click', async function () {
        const ageConfirmed = !!(guestAgeConfirm && guestAgeConfirm.checked);

        if (!ageConfirmed) {
            if (guestError) guestError.textContent = i18n.t('register.err_age_confirm');
            return;
        }

        guestContinue.disabled = true;

        try {
            const response = await fetch('/auth/guest', {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({ age_confirmed: ageConfirmed, captcha_telemetry: false })
            });
            const data = await response.json().catch(() => null);

            if (!response.ok || !data || !data.token) {
                if (guestError) {
                    guestError.textContent = (data && data.code) ? i18n.t(data.code) : i18n.t('login.err_no_token');
                }
                guestContinue.disabled = false;
                return;
            }

            localStorage.removeItem('authToken');
            localStorage.removeItem('username');
            sessionStorage.setItem('authToken', data.token);
            sessionStorage.removeItem('username');

            window.location.href = 'menu.html';
        } catch (err) {
            console.error('[index] guest fetch error:', err);
            if (guestError) guestError.textContent = i18n.t('login.err_no_connection');
            guestContinue.disabled = false;
        }
    });
}

const COOKIE_KEY = 'cookieAccepted';
const cookieNotice = document.getElementById('cookieNotice');
const cookieAccept = document.getElementById('cookieAccept');

if (cookieNotice) {
    let accepted = false;
    try {
        accepted = localStorage.getItem(COOKIE_KEY) === '1';
    } catch (err) { }
    if (!accepted) cookieNotice.classList.remove('hidden');
}

if (cookieAccept) {
    cookieAccept.addEventListener('click', function () {
        try {
            localStorage.setItem(COOKIE_KEY, '1');
        } catch (err) { }
        cookieNotice.classList.add('hidden');

        fetch('/consent/cookie', { method: 'POST' }).catch(() => { });
    });
}