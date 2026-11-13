// client/js/game/emojiSprites.js
export function createEmojiSprites(pixelSize = 32) {
    const sprites = {};
    const canvas = document.createElement('canvas');
    canvas.width = pixelSize;
    canvas.height = pixelSize;
    const ctx = canvas.getContext('2d');
    ctx.imageSmoothingEnabled = false;
    ctx.font = `${pixelSize}px "Apple Color Emoji", "Segoe UI Emoji", "Noto Color Emoji", sans-serif`;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';

    ctx.clearRect(0, 0, pixelSize, pixelSize);
    ctx.fillText('❗', pixelSize / 2, pixelSize / 2);
    const errorSprite = new Image();
    errorSprite.src = canvas.toDataURL();
    sprites.error = errorSprite;

    ctx.clearRect(0, 0, pixelSize, pixelSize);
    ctx.fillText('🛡️', pixelSize / 2, pixelSize / 2);
    const shieldSprite = new Image();
    shieldSprite.src = canvas.toDataURL();
    sprites.shield = shieldSprite;

    return sprites;
}