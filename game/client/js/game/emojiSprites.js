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

    function makeSprite(emoji, key) {
        ctx.clearRect(0, 0, pixelSize, pixelSize);
        ctx.fillText(emoji, pixelSize / 2, pixelSize / 2);

        const img = new Image();
        img.src = canvas.toDataURL();

        sprites[key] = img;
    }

    makeSprite('❗', 'error');
    makeSprite('🛡️', 'shield');

    return sprites;
}