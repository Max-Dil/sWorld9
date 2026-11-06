let PIXEL_SIZE = 0;
const Particles = {
    explosions: [],

    init (_PIXEL_SIZE_) {
        PIXEL_SIZE = _PIXEL_SIZE_;
    },

    updateExplosion(particles) {
        if (!Array.isArray(particles)) {
            console.error('particles is not an array:', particles);
            return;
        }

        for (let i = 0; i < particles.length; i++) {
            const particle = particles[i];

            if (typeof particle === 'object' && particle !== null) {
                switch(particle.type) {
                    case 'explosion':
                        particle.x += particle.xVelocity;
                        particle.y += particle.yVelocity;
                        particle.alpha -= particle.decayRate;
                        particle.size -= 0.05;
                        
                        if (particle.alpha <= 0 || particle.size <= 0) {
                            particles.splice(i, 1);
                            i--;
                        }
                        break;
                        
                    case 'bullet':
                        const dx = particle.targetX - particle.x;
                        const dy = particle.targetY - particle.y;
                        const distance = Math.sqrt(dx * dx + dy * dy);
                        
                        if (distance < particle.speed) {
                            particles.splice(i, 1);
                            i--;
                        } else {
                            particle.x += (dx / distance) * particle.speed;
                            particle.y += (dy / distance) * particle.speed;
                        }
                        break;
                        
                    default:
                        console.warn('Unknown particle type:', particle.type);
                        particles.splice(i, 1);
                        i--;
                }
            } else {
                console.warn('Invalid particle:', particle);
                particles.splice(i, 1);
                i--;
            }
        }
    },

    createParticles(x, y, _size = false, color, numParticles = 20, particleType = "explosion", x2, y2) {
        const particles = [];
        x = Number(x);
        y = Number(y);
        
        if (particleType === "explosion") {
            for (let i = 0; i < numParticles; i++) {
                const angle = Math.random() * Math.PI * 2;
                const speed = Math.random() * 5 + 2;
                const xVelocity = Math.cos(angle) * speed;
                const yVelocity = Math.sin(angle) * speed;
                const size = _size || (Math.random() * 3 + 1);

                const newParticle = {
                    type: 'explosion',
                    x: x * PIXEL_SIZE + PIXEL_SIZE / 2,
                    y: y * PIXEL_SIZE + PIXEL_SIZE / 2,
                    size: size,
                    color: color,
                    xVelocity: xVelocity,
                    yVelocity: yVelocity,
                    alpha: 1,
                    decayRate: Math.random() * 0.02 + 0.01
                };
                particles.push(newParticle);
            }
        } 
        else if (particleType === "bullet") {
            x2 = Number(x2);
            y2 = Number(y2);
            for (let i = 0; i < numParticles; i++) {
                const speed = Math.random() * 5 + 2;
                const size = Math.random() * 3 + 1;
                const newParticle = {
                    type: 'bullet',
                    x: x * PIXEL_SIZE + PIXEL_SIZE / 2,
                    y: y * PIXEL_SIZE + PIXEL_SIZE / 2,
                    targetX: x2 * PIXEL_SIZE + PIXEL_SIZE / 2,
                    targetY: y2 * PIXEL_SIZE + PIXEL_SIZE / 2,
                    size: size,
                    color: color,
                    speed: speed
                };
                particles.push(newParticle);
            }
        }
        
        this.explosions.push(particles);
        return particles;
    },

    drawExplosion(particles, ctx) {
        for (let i = 0; i < particles.length; i++) {
            const particle = particles[i];
            ctx.beginPath();
            
            if (particle.type === 'explosion') {
                ctx.arc(particle.x, particle.y, particle.size, 0, Math.PI * 2);
            } else if (particle.type === 'bullet') {
                ctx.rect(particle.x - particle.size/2, particle.y - particle.size/2, particle.size, particle.size);
            }
            
            ctx.fillStyle = particle.color;
            ctx.globalAlpha = particle.alpha || 1;
            ctx.fill();
            ctx.closePath();
            ctx.globalAlpha = 1;
        }
    },

    updateAndDrawAll(ctx) {
        for (const explosion of this.explosions) {
            this.drawExplosion(explosion, ctx);
            this.updateExplosion(explosion);
        }
        this.explosions = this.explosions.filter(explosion => explosion.length > 0);
    },

    clear() {
        this.explosions = [];
    }
};

export default Particles;