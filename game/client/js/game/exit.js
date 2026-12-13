// client/js/game/exit.js
import { dialogs } from '/js/game/dialogs.js';
import { sendAsyncMessage, closeWebSocket, MAIN_URL } from '/js/game/websockets.js';
import { t as text } from '/js/game/panels.js';
import { playSfx } from '/js/game/audio.js';

const KEY_TOKEN = 'authToken';
const KEY_USERNAME = 'username';

function clearClientData() {
    localStorage.removeItem(KEY_TOKEN);
    localStorage.removeItem(KEY_USERNAME);
    sessionStorage.removeItem(KEY_TOKEN);
    sessionStorage.removeItem(KEY_USERNAME);
}

async function leaveToMain() {
    try {
        await sendAsyncMessage('user_exit', {}, 3000);
    } catch (err) {
        console.error('[game/exit] failed to end session:', err);
    }
    closeWebSocket();
    clearClientData();
    window.location.replace(MAIN_URL);
}

async function confirmExit() {
    playSfx('sfx_warning');
    const confirmed = await dialogs.confirm({
        tone: 'danger',
        title: text('game.exit_title'),
        message: text('game.exit_message'),
        confirmText: text('game.exit_confirm')
    });
    if (confirmed) await leaveToMain();
}

export function exitGame() {
    confirmExit();
}