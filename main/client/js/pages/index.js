// client/js/pages/index.js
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

        const count = Math.min(20, Math.floor((w * h) / 38000));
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