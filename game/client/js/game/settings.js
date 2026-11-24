// client/js/game/settings.js
import { createPanel, el, svgEl, t } from '/js/game/panels.js';

const STORAGE_KEY = 'sworld_settings';
const FPS_VALUES = [30, 60];
const GRAPHICS_VALUES = ['pixel', 'vector'];

const defaults = { fps: 60, sound: true, graphics: 'vector' };

let ctrl = null;
let panel = null;
let fpsGroup = null;
let soundInput = null;
let graphicsGroup = null;

function load() {
    try {
        const raw = localStorage.getItem(STORAGE_KEY);
        if (!raw) return { ...defaults };
        const parsed = JSON.parse(raw);
        const settings = { ...defaults };
        if (parsed.fps === 30 || parsed.fps === 60) settings.fps = parsed.fps;
        if (typeof parsed.sound === 'boolean') settings.sound = parsed.sound;
        if (parsed.graphics === 'pixel' || parsed.graphics === 'vector') settings.graphics = parsed.graphics;
        return settings;
    } catch (err) {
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
    get graphics() { return current.graphics; },
    get fpsInterval() { return 1000 / current.fps; }
};

function setSetting(key, value) {
    if (current[key] === value) return;
    current[key] = value;
    persist();
    syncControls();

    if (key === 'graphics' && value === 'pixel') {
        import('/js/game/websockets.js').then(({ sendAsyncMessage }) => {
            sendAsyncMessage('quests_pixel', {}).catch(() => { });
        });
    }
}

function syncToggleGroup(group, value, parse) {
    const buttons = group.children;
    for (let i = 0; i < buttons.length; i++) {
        const active = parse(buttons[i].dataset.value) === value;
        buttons[i].classList.toggle('st-active', active);
        buttons[i].setAttribute('aria-pressed', String(active));
    }
}

function syncControls() {
    if (!panel) return;
    syncToggleGroup(fpsGroup, current.fps, Number);
    if (soundInput) soundInput.checked = current.sound;
    syncToggleGroup(graphicsGroup, current.graphics, value => value);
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

function buildSwitch() {
    const label = el('label', 'st-switch');
    soundInput = document.createElement('input');
    soundInput.type = 'checkbox';
    soundInput.setAttribute('aria-label', t('settings.sound'));
    const slider = el('span', 'st-slider');
    label.appendChild(soundInput);
    label.appendChild(slider);
    soundInput.addEventListener('change', () => setSetting('sound', soundInput.checked));
    return label;
}

function buildItem(labelKey, control) {
    const item = el('div', 'st-item');
    item.appendChild(el('span', 'st-label', t(labelKey)));
    item.appendChild(control);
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
        }
    });
    panel = ctrl.panel;

    const body = el('div', 'st-body');
    fpsGroup = buildToggleGroup('fps', FPS_VALUES, ['30', '60']);
    body.appendChild(buildItem('settings.fps', fpsGroup));
    body.appendChild(buildItem('settings.sound', buildSwitch()));
    graphicsGroup = buildToggleGroup('graphics', GRAPHICS_VALUES, [t('settings.graphics_pixel'), t('settings.graphics_vector')]);
    body.appendChild(buildItem('settings.graphics', graphicsGroup));
    panel.appendChild(body);

    ctrl.open();
    syncControls();
}

export function openSettings() {
    open();
}