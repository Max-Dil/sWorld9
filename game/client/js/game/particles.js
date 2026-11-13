// client/js/game/particles.js
let PIXEL_SIZE = 0;

const Particles = {
    explosions: [],

    init(pixelSize) {
        PIXEL_SIZE = pixelSize;
    },

    createParticles(x, y, size = false, color, numParticles = 20, particleType = "explosion", x2, y2) {
        x = Number(x);
        y = Number(y);
        if (particleType === "bullet") {
            x2 = Number(x2);
            y2 = Number(y2);
            for (let i = 0; i < numParticles; i++) {
                this.explosions.push({
                    type: 'bullet',
                    x: x * PIXEL_SIZE + PIXEL_SIZE / 2,
                    y: y * PIXEL_SIZE + PIXEL_SIZE / 2,
                    targetX: x2 * PIXEL_SIZE + PIXEL_SIZE / 2,
                    targetY: y2 * PIXEL_SIZE + PIXEL_SIZE / 2,
                    size: Math.random() * 3 + 1,
                    color: color,
                    speed: Math.random() * 5 + 2
                });
            }
            return;
        }
        for (let i = 0; i < numParticles; i++) {
            const angle = Math.random() * Math.PI * 2;
            const speed = Math.random() * 5 + 2;
            this.explosions.push({
                type: 'explosion',
                x: x * PIXEL_SIZE + PIXEL_SIZE / 2,
                y: y * PIXEL_SIZE + PIXEL_SIZE / 2,
                size: size || (Math.random() * 3 + 1),
                color: color,
                xVelocity: Math.cos(angle) * speed,
                yVelocity: Math.sin(angle) * speed,
                alpha: 1,
                decayRate: Math.random() * 0.02 + 0.01
            });
        }
    },

    updateAndDrawAll(ctx) {
        const list = this.explosions;
        for (let i = 0; i < list.length; i++) {
            const p = list[i];
            if (p.type === 'bullet') {
                ctx.fillStyle = p.color;
                ctx.globalAlpha = 1;
                ctx.fillRect(p.x - p.size / 2, p.y - p.size / 2, p.size, p.size);
                const dx = p.targetX - p.x;
                const dy = p.targetY - p.y;
                const distance = Math.sqrt(dx * dx + dy * dy);
                if (distance < p.speed) {
                    list[i] = list[list.length - 1];
                    list.pop();
                    i--;
                } else {
                    p.x += (dx / distance) * p.speed;
                    p.y += (dy / distance) * p.speed;
                }
                continue;
            }
            ctx.beginPath();
            ctx.arc(p.x, p.y, p.size, 0, Math.PI * 2);
            ctx.fillStyle = p.color;
            ctx.globalAlpha = p.alpha;
            ctx.fill();
            p.x += p.xVelocity;
            p.y += p.yVelocity;
            p.alpha -= p.decayRate;
            p.size -= 0.05;
            if (p.alpha <= 0 || p.size <= 0) {
                list[i] = list[list.length - 1];
                list.pop();
                i--;
            }
        }
        ctx.globalAlpha = 1;
    },

    clear() {
        this.explosions.length = 0;
    }
};

export default Particles;