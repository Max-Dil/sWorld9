// client/js/pages/register.js
const API = "http://127.0.0.1:8080/auth/register";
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

const form = document.getElementById('registerForm');
const submitBtn = document.getElementById('submitBtn');
const messageContainer = document.getElementById('messageContainer');

function showMessage(text, type) {
    messageContainer.innerHTML = `<div class="message ${type}">${text}</div>`;
    if (type === 'error') {
        setTimeout(() => {
            const message = messageContainer.querySelector('.message');
            if (message) {
                message.style.opacity = '0';
                message.style.transition = 'opacity 0.5s';
                setTimeout(() => {
                    if (messageContainer.contains(message)) {
                        message.remove();
                    }
                }, 500);
            }
        }, 5000);
    }
}

function setLoading(isLoading) {
    if (isLoading) {
        submitBtn.disabled = true;
        submitBtn.textContent = i18n.t('register.submit_loading');
    } else {
        submitBtn.disabled = false;
        submitBtn.textContent = i18n.t('register.submit');
    }
}

function validateForm(nickname, password, confirm, agreeTerms) {
    const nicknameRegex = /^[a-zA-Z0-9_]+$/;
    if (!nicknameRegex.test(nickname)) {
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

    if (!agreeTerms) {
        showMessage(i18n.t('register.err_terms'), 'error');
        return false;
    }

    return true;
}

form.addEventListener('submit', async function (e) {
    e.preventDefault();

    const nickname = document.getElementById('nickname').value.trim();
    const password = document.getElementById('password').value;
    const confirm = document.getElementById('confirm-password').value;
    const agreeTerms = document.getElementById('agreeTerms').checked;

    messageContainer.innerHTML = '';

    if (!validateForm(nickname, password, confirm, agreeTerms)) {
        return;
    }

    setLoading(true);

    try {
        const response = await fetch(API, {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json'
            },
            body: JSON.stringify({
                username: nickname,
                password: password
            })
        });

        const data = await response.json();

        if (!response.ok) {
            showMessage((data && data.code) ? i18n.t(data.code) : i18n.t('register.err_failed'), 'error');
            setLoading(false);
            return;
        }

        showMessage(i18n.t('register.done'), 'success');
        form.reset();
        setLoading(false);
    } catch (err) {
        showMessage(i18n.t('register.err_no_connection'), 'error');
        setLoading(false);
    }
});

document.getElementById('nickname').addEventListener('input', function (e) {
    const value = e.target.value;
    const regex = /^[a-zA-Z0-9_]*$/;
    if (!regex.test(value)) {
        e.target.classList.add('error');
    } else {
        e.target.classList.remove('error');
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