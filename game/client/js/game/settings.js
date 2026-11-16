// client/js/game/settings.js
const STORAGE_KEY = 'sworld_settings';
const EXIT_DURATION = 180;
const FPS_VALUES = [30, 60];
const GRAPHICS_VALUES = ['pixel', 'vector'];
const FOCUSABLE = 'button:not([disabled]), input:not([disabled])';
const SVG_NS = 'http://www.w3.org/2000/svg';
const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');

const defaults = { fps: 60, sound: true, graphics: 'vector' };

let current = null;
let overlay = null;
let panel = null;
let restoreBtn = null;
let focusTarget = null;
let previousFocus = null;
let closing = false;
let collapsed = false;
let fpsGroup = null;
let soundInput = null;
let graphicsGroup = null;

function text(key, params) {
    return window.i18n ? window.i18n.t(key, params) : key;
}

function element(tag, className, content) {
    const el = document.createElement(tag);
    if (className) el.className = className;
    if (content !== undefined) el.textContent = content;
    return el;
}

function svgElement(tag, attrs) {
    const el = document.createElementNS(SVG_NS, tag);
    for (const key in attrs) el.setAttribute(key, attrs[key]);
    return el;
}

function buildMiniIcon() {
    const svg = svgElement('svg', { viewBox: '0 0 26 20', 'aria-hidden': 'true' });
    svg.appendChild(svgElement('rect', { x: 0.5, y: 0.5, width: 25, height: 19, rx: 3, fill: 'none', stroke: '#9a9a9a' }));
    svg.appendChild(svgElement('line', { x1: 9, y1: 3.5, x2: 17, y2: 3.5, stroke: '#9a9a9a', 'stroke-width': 1.5, 'stroke-linecap': 'round' }));
    svg.appendChild(svgElement('rect', { x: 3.5, y: 6.2, width: 7, height: 2.2, rx: 1, fill: '#e8e8e8' }));
    svg.appendChild(svgElement('rect', { x: 13.8, y: 5.6, width: 4.2, height: 3.4, rx: 1, fill: '#565656' }));
    svg.appendChild(svgElement('rect', { x: 18.6, y: 5.6, width: 4.2, height: 3.4, rx: 1, fill: '#e8e8e8' }));
    svg.appendChild(svgElement('rect', { x: 3.5, y: 11, width: 8, height: 2.2, rx: 1, fill: '#6f6f6f' }));
    svg.appendChild(svgElement('rect', { x: 16, y: 10.2, width: 6.5, height: 4.6, rx: 2.3, fill: '#6fd08c' }));
    svg.appendChild(svgElement('circle', { cx: 20.7, cy: 12.5, r: 1.6, fill: '#101010' }));
    return svg;
}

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

current = load();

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
    const group = element('div', 'st-controls');
    group.setAttribute('role', 'group');
    group.setAttribute('aria-label', text('settings.' + key));
    for (let i = 0; i < values.length; i++) {
        const btn = element('button', 'st-toggle', labels[i]);
        btn.type = 'button';
        btn.dataset.value = String(values[i]);
        btn.addEventListener('click', () => setSetting(key, values[i]));
        group.appendChild(btn);
    }
    return group;
}

function buildSwitch() {
    const label = element('label', 'st-switch');
    soundInput = document.createElement('input');
    soundInput.type = 'checkbox';
    soundInput.setAttribute('aria-label', text('settings.sound'));
    const slider = element('span', 'st-slider');
    label.appendChild(soundInput);
    label.appendChild(slider);
    soundInput.addEventListener('change', () => setSetting('sound', soundInput.checked));
    return label;
}

function buildItem(labelKey, control) {
    const item = element('div', 'st-item');
    item.appendChild(element('span', 'st-label', text(labelKey)));
    item.appendChild(control);
    return item;
}

function buildGrab() {
    const grab = element('button', 'st-grab');
    grab.type = 'button';
    grab.setAttribute('aria-label', text('settings.collapse'));
    grab.addEventListener('click', collapse);
    return grab;
}

function buildHeader() {
    const header = element('header', 'st-header');
    const title = element('h2', 'st-title', text('settings.title'));
    title.id = 'settings-title';
    header.appendChild(title);
    const closeBtn = element('button', 'st-icon-btn', '×');
    closeBtn.type = 'button';
    closeBtn.setAttribute('aria-label', text('settings.close'));
    closeBtn.addEventListener('click', close);
    focusTarget = closeBtn;
    header.appendChild(closeBtn);
    return header;
}

function buildBody() {
    const body = element('div', 'st-body');
    fpsGroup = buildToggleGroup('fps', FPS_VALUES, ['30', '60']);
    body.appendChild(buildItem('settings.fps', fpsGroup));
    body.appendChild(buildItem('settings.sound', buildSwitch()));
    graphicsGroup = buildToggleGroup('graphics', GRAPHICS_VALUES, [text('settings.graphics_pixel'), text('settings.graphics_vector')]);
    body.appendChild(buildItem('settings.graphics', graphicsGroup));
    return body;
}

function restore() {
    if (!overlay || !collapsed) return;
    collapsed = false;
    overlay.classList.remove('st-hidden');
    if (restoreBtn) {
        restoreBtn.remove();
        restoreBtn = null;
    }
    if (focusTarget) focusTarget.focus({ preventScroll: true });
}

function collapse() {
    if (!overlay || closing || collapsed) return;
    collapsed = true;
    overlay.classList.add('st-hidden');
    restoreBtn = element('button', 'st-restore');
    restoreBtn.type = 'button';
    restoreBtn.setAttribute('aria-label', text('settings.restore'));
    restoreBtn.appendChild(buildMiniIcon());
    restoreBtn.addEventListener('click', restore);
    document.body.appendChild(restoreBtn);
}

function close() {
    if (!overlay || closing) return;
    closing = true;
    overlay.classList.add('st-leaving');
    const finish = () => {
        overlay.removeEventListener('pointerdown', handlePointerDown);
        overlay.removeEventListener('keydown', handleKeydown);
        overlay.remove();
        document.documentElement.classList.remove('st-open');
        overlay = null;
        panel = null;
        fpsGroup = null;
        graphicsGroup = null;
        soundInput = null;
        focusTarget = null;
        if (restoreBtn) {
            restoreBtn.remove();
            restoreBtn = null;
        }
        collapsed = false;
        if (previousFocus && document.contains(previousFocus)) {
            previousFocus.focus({ preventScroll: true });
        }
        previousFocus = null;
    };
    if (reducedMotion.matches) finish();
    else setTimeout(finish, EXIT_DURATION);
}

function handleKeydown(event) {
    if (event.key === 'Escape') {
        event.preventDefault();
        event.stopPropagation();
        close();
        return;
    }
    if (event.key !== 'Tab' || !panel) return;
    const items = Array.from(panel.querySelectorAll(FOCUSABLE));
    if (!items.length) return;
    const first = items[0];
    const last = items[items.length - 1];
    if (event.shiftKey && document.activeElement === first) {
        event.preventDefault();
        last.focus();
    } else if (!event.shiftKey && document.activeElement === last) {
        event.preventDefault();
        first.focus();
    }
}

function handlePointerDown(event) {
    if (event.target === overlay) close();
}

function open() {
    if (overlay || !document.body) return;
    previousFocus = document.activeElement;
    closing = false;
    collapsed = false;
    overlay = element('div', 'st-overlay st-entering');
    panel = element('section', 'st-panel');
    panel.setAttribute('role', 'dialog');
    panel.setAttribute('aria-modal', 'true');
    panel.setAttribute('aria-labelledby', 'settings-title');
    panel.appendChild(buildGrab());
    panel.appendChild(buildHeader());
    panel.appendChild(buildBody());
    overlay.appendChild(panel);
    overlay.addEventListener('pointerdown', handlePointerDown);
    overlay.addEventListener('keydown', handleKeydown);
    document.body.appendChild(overlay);
    document.documentElement.classList.add('st-open');
    syncControls();
    requestAnimationFrame(() => {
        overlay.classList.remove('st-entering');
        if (focusTarget) focusTarget.focus({ preventScroll: true });
    });
}

export function openSettings() {
    open();
}