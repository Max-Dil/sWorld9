// client/js/game/settings.js
import { createPanel, el, svgEl, appendEnergyCost, t } from '/js/game/panels.js';
import { applyAudioSettings, playSfx } from '/js/game/audio.js';
import { showNotification } from '/js/game/notifications.js';
import { openPremiumAd } from '/js/game/premium.js';

const STORAGE_KEY = 'sworld_settings';
const FPS_VALUES = [30, 60];
const GRAPHICS_VALUES = ['pixel', 'vector'];
const VOLUME_STEP = 5;

const defaults = {
    fps: 60,
    sound: true,
    music: true,
    graphics: 'vector',
    grid: true,
    soundVolume: 50,
    musicVolume: 70
};

let ctrl = null;
let panel = null;
let fpsGroup = null;
let graphicsGroup = null;
let gridInput = null;
let soundInput = null;
let musicInput = null;
let soundRange = null;
let musicRange = null;
let colorSwatch = null;
let colorApply = null;
let colorHint = null;
let colorPremium = null;
let colorUser = null;

function clampVolume(value, fallback) {
    const number = Number(value);
    if (!Number.isFinite(number)) return fallback;
    return Math.min(100, Math.max(0, Math.round(number)));
}

function load() {
    try {
        const raw = localStorage.getItem(STORAGE_KEY);
        if (!raw) return { ...defaults };
        const parsed = JSON.parse(raw);
        const settings = { ...defaults };
        if (parsed.fps === 30 || parsed.fps === 60) settings.fps = parsed.fps;
        if (typeof parsed.sound === 'boolean') settings.sound = parsed.sound;
        if (typeof parsed.music === 'boolean') settings.music = parsed.music;
        if (parsed.graphics === 'pixel' || parsed.graphics === 'vector') settings.graphics = parsed.graphics;
        if (typeof parsed.grid === 'boolean') settings.grid = parsed.grid;
        settings.soundVolume = clampVolume(parsed.soundVolume, defaults.soundVolume);
        settings.musicVolume = clampVolume(parsed.musicVolume, defaults.musicVolume);
        return settings;
    } catch (err) {
        console.error('[game/client/js/game/settings.js] Error:', err);
        return { ...defaults };
    }
}

function persist() {
    try {
        localStorage.setItem(STORAGE_KEY, JSON.stringify(current));
    } catch (err) { }
}

const current = load();

export const gameSettings = {
    get fps() { return current.fps; },
    get sound() { return current.sound; },
    get music() { return current.music; },
    get graphics() { return current.graphics; },
    get grid() { return current.grid; },
    get soundVolume() { return current.soundVolume / 100; },
    get musicVolume() { return current.musicVolume / 100; },
    get fpsInterval() { return 1000 / current.fps; }
};

function applyAudio() {
    applyAudioSettings({
        sound: current.sound,
        music: current.music,
        sfxVolume: current.soundVolume / 100,
        musicVolume: current.musicVolume / 100
    });
}

function setSetting(key, value) {
    if (current[key] === value) return;
    current[key] = value;
    persist();
    syncControls();
    applyAudio();

    if (key === 'graphics' && value === 'pixel') {
        import('/js/game/websockets.js').then(({ sendAsyncMessage }) => {
            sendAsyncMessage('quests_pixel', {}).catch(() => { });
        });
    }
}

function syncToggleGroup(group, value, parse) {
    if (!group) return;
    const buttons = group.children;
    for (let i = 0; i < buttons.length; i++) {
        const active = parse(buttons[i].dataset.value) === value;
        buttons[i].classList.toggle('st-active', active);
        buttons[i].setAttribute('aria-pressed', String(active));
    }
}

function syncRange(input, value) {
    if (!input) return;
    input.value = String(value);
    const fill = input.parentElement.firstElementChild.firstElementChild;
    if (fill) fill.style.width = value + '%';
}
function syncControls() {
    if (!panel) return;
    syncToggleGroup(fpsGroup, current.fps, Number);
    syncToggleGroup(graphicsGroup, current.graphics, value => value);
    if (gridInput) gridInput.checked = current.grid;
    if (soundInput) soundInput.checked = current.sound;
    if (musicInput) musicInput.checked = current.music;
    syncRange(soundRange, current.soundVolume);
    syncRange(musicRange, current.musicVolume);
}

function buildToggleGroup(key, values, labels) {
    const group = el('div', 'st-controls');
    group.setAttribute('role', 'group');
    group.setAttribute('aria-label', t('settings.' + key));
    for (let i = 0; i < values.length; i++) {
        const btn = el('button', 'st-toggle', labels[i]);
        btn.type = 'button';
        btn.dataset.value = String(values[i]);
        btn.addEventListener('click', () => setSetting(key, values[i]));
        group.appendChild(btn);
    }
    return group;
}

function buildSwitch(key) {
    const label = el('label', 'st-switch');
    const input = document.createElement('input');
    input.type = 'checkbox';
    input.setAttribute('aria-label', t('settings.' + key));
    label.appendChild(input);
    label.appendChild(el('span', 'st-slider'));
    input.addEventListener('change', () => {
        setSetting(key, input.checked);
        playSfx('sfx_toggle');
    });
    return { label, input };
}

function buildRange(key) {
    const wrap = el('div', 'st-volume');
    const track = el('span', 'st-range-track');
    track.appendChild(el('span', 'st-range-fill'));
    const input = document.createElement('input');
    input.type = 'range';
    input.className = 'st-range';
    input.min = '0';
    input.max = '100';
    input.step = String(VOLUME_STEP);
    input.setAttribute('aria-label', t('settings.' + key));
    wrap.appendChild(track);
    wrap.appendChild(input);
    input.addEventListener('input', () => {
        const value = clampVolume(input.value, defaults[key]);
        current[key] = value;
        const fill = track.firstElementChild;
        if (fill) fill.style.width = value + '%';
        persist();
        applyAudio();
    });
    input.addEventListener('change', () => playSfx('sfx_toggle'));
    return { wrap, input };
}

function buildItem(labelKey, control) {
    const item = el('div', 'st-item');
    item.appendChild(el('span', 'st-label', t(labelKey)));
    item.appendChild(control);
    return item;
}

function buildStackedItem(labelKey, control) {
    const item = el('div', 'st-item st-item-stack');
    item.appendChild(el('span', 'st-label', t(labelKey)));
    item.appendChild(control);
    return item;
}

function isPremiumActive(user) {
    if (!user) return false;
    const flag = user.is_premium === true || user.is_premium === 1;
    if (!flag) return false;
    const until = user.premium_until;
    return typeof until !== 'number' || until > Date.now() / 1000;
}

function syncColorItem() {
    if (!colorSwatch) return;
    const premium = isPremiumActive(colorUser);
    const color = colorUser && typeof colorUser.color === 'string' ? colorUser.color : '#ffffff';
    colorSwatch.style.background = color;
    colorApply.disabled = !premium;
    colorPremium.hidden = premium;
    colorHint.textContent = premium ? t('settings.color_hint') : t('settings.color_premium_hint');
}

async function applyColor() {
    if (!isPremiumActive(colorUser)) {
        openPremiumAd();
        return;
    }

    colorApply.disabled = true;

    try {
        const { sendAsyncMessage, sendMessage } = await import('/js/game/websockets.js');
        const response = await sendAsyncMessage('user_color_set', {});
        if (response && response.data && typeof response.data.color === 'string') {
            colorUser.color = response.data.color;
        }
        syncColorItem();
        showNotification(t('settings.color_changed'), 'success');
        sendMessage('user_get_data');
    } catch (err) {
        console.error('[game/client/js/game/settings.js] Error:', err);
        showNotification(String(err && err.message ? err.message : err), 'error');
    } finally {
        syncColorItem();
    }
}

async function loadColor() {
    if (!colorSwatch) return;

    try {
        const { sendAsyncMessage } = await import('/js/game/websockets.js');
        const response = await sendAsyncMessage('user_get_data');
        if (!panel || !colorSwatch) return;
        const user = response && response.data;
        if (!user) throw new Error('user_get_data_empty');
        colorUser = user;
        syncColorItem();
    } catch (err) {
        console.error('[game/client/js/game/settings.js] Error:', err);
        if (!colorSwatch) return;
        colorHint.textContent = t('settings.color_unavailable');
    }
}

function buildColorItem() {
    const item = el('div', 'st-item st-item-stack');
    item.appendChild(el('span', 'st-label', t('settings.color')));

    const control = el('div', 'st-color');
    const swatch = el('span', 'st-color-swatch');
    swatch.setAttribute('aria-hidden', 'true');

    const apply = el('button', 'st-color-apply', t('settings.color_apply'));
    apply.type = 'button';
    apply.disabled = true;
    appendEnergyCost(apply, 1);
    apply.addEventListener('click', applyColor);

    const hint = el('span', 'st-color-hint', t('settings.color_hint'));

    const premium = el('button', 'st-color-premium', t('settings.color_premium'));
    premium.type = 'button';
    premium.hidden = true;
    premium.addEventListener('click', openPremiumAd);

    control.appendChild(swatch);
    control.appendChild(apply);
    item.appendChild(control);
    item.appendChild(hint);
    item.appendChild(premium);

    colorSwatch = swatch;
    colorApply = apply;
    colorHint = hint;
    colorPremium = premium;

    return item;
}

function glyph() {
    return [
        svgEl('rect', { x: 3.5, y: 6.2, width: 7, height: 2.2, rx: 1, fill: '#e8e8e8' }),
        svgEl('rect', { x: 13.8, y: 5.6, width: 4.2, height: 3.4, rx: 1, fill: '#565656' }),
        svgEl('rect', { x: 18.6, y: 5.6, width: 4.2, height: 3.4, rx: 1, fill: '#e8e8e8' }),
        svgEl('rect', { x: 3.5, y: 11, width: 8, height: 2.2, rx: 1, fill: '#6f6f6f' }),
        svgEl('rect', { x: 16, y: 10.2, width: 6.5, height: 4.6, rx: 2.3, fill: '#6fd08c' }),
        svgEl('circle', { cx: 20.7, cy: 12.5, r: 1.6, fill: '#101010' })
    ];
}

function open() {
    if (ctrl || !document.body) return;
    ctrl = createPanel({
        width: 320,
        title: t('settings.title'),
        id: 'settings-title',
        glyph,
        onClose: () => {
            ctrl = null;
            panel = null;
            fpsGroup = null;
            graphicsGroup = null;
            gridInput = null;
            soundInput = null;
            musicInput = null;
            soundRange = null;
            musicRange = null;
            colorSwatch = null;
            colorApply = null;
            colorHint = null;
            colorPremium = null;
            colorUser = null;
        }
    });
    panel = ctrl.panel;

    const body = el('div', 'st-body');

    fpsGroup = buildToggleGroup('fps', FPS_VALUES, ['30', '60']);
    body.appendChild(buildItem('settings.fps', fpsGroup));

    graphicsGroup = buildToggleGroup('graphics', GRAPHICS_VALUES, [t('settings.graphics_pixel'), t('settings.graphics_vector')]);
    body.appendChild(buildItem('settings.graphics', graphicsGroup));

    body.appendChild(buildColorItem());

    const gridSwitch = buildSwitch('grid');
    gridInput = gridSwitch.input;
    body.appendChild(buildItem('settings.grid', gridSwitch.label));

    const musicSwitch = buildSwitch('music');
    musicInput = musicSwitch.input;
    body.appendChild(buildItem('settings.music', musicSwitch.label));

    const musicVolume = buildRange('musicVolume');
    musicRange = musicVolume.input;
    body.appendChild(buildStackedItem('settings.music_volume', musicVolume.wrap));

    const soundSwitch = buildSwitch('sound');
    soundInput = soundSwitch.input;
    body.appendChild(buildItem('settings.sound', soundSwitch.label));

    const soundVolume = buildRange('soundVolume');
    soundRange = soundVolume.input;
    body.appendChild(buildStackedItem('settings.sound_volume', soundVolume.wrap));

    panel.appendChild(body);

    ctrl.open();
    syncControls();
    loadColor();
}

export function openSettings() {
    open();
}

applyAudio();