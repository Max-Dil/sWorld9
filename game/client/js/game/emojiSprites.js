// client/js/game/emojiSprites.js
export function createEmojiSprites(pixelSize = 32) {
    const sprites = { high: {}, low: {} };
    const canvas = document.createElement('canvas');
    const ctx = canvas.getContext('2d');
    const sizes = [256, pixelSize];
    const targets = [sprites.high, sprites.low];
    for (let i = 0; i < sizes.length; i++) {
        const size = sizes[i];
        const target = targets[i];
        canvas.width = size;
        canvas.height = size;
        ctx.font = `${size}px "Apple Color Emoji", "Segoe UI Emoji", "Noto Color Emoji", sans-serif`;
        ctx.textAlign = 'center';
        ctx.textBaseline = 'middle';
        ctx.clearRect(0, 0, size, size);
        ctx.fillText('❗', size / 2, size / 2);
        const errorSprite = new Image();
        errorSprite.src = canvas.toDataURL();
        target.error = errorSprite;
        ctx.clearRect(0, 0, size, size);
        ctx.fillText('🛡️', size / 2, size / 2);
        const shieldSprite = new Image();
        shieldSprite.src = canvas.toDataURL();
        target.shield = shieldSprite;
    }
    return sprites;
}
