// client/js/game/panels.js
import { playSfx, pushScene, popScene } from '/js/game/audio.js';

const SVG_NS = 'http://www.w3.org/2000/svg';
const EXIT_DURATION = 180;
const RESTORE_BASE = 10;
const RESTORE_STEP = 48;
const FOCUSABLE = 'button:not([disabled]), input:not([disabled]), select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])';

const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');

const minimized = [];
let openCount = 0;
let idCounter = 0;

export function t(key, params) {
    return window.i18n ? window.i18n.t(key, params) : key;
}

export function el(tag, className, content) {
    const el = document.createElement(tag);
    if (className) el.className = className;
    if (content !== undefined) el.textContent = content;
    return el;
}

export function svgEl(tag, attrs) {
    const el = document.createElementNS(SVG_NS, tag);
    for (const key in attrs) el.setAttribute(key, attrs[key]);
    return el;
}

export function appendEnergyCost(button, amount) {
    const badge = el('span', 'panel-cost');
    badge.appendChild(document.createTextNode(String(amount)));
    const icon = document.createElement('img');
    icon.src = 'res/images/other/lightning.png';
    icon.alt = '';
    icon.draggable = false;
    badge.appendChild(icon);
    button.appendChild(badge);
}

export function miniIcon(glyph) {
    const svg = svgEl('svg', { viewBox: '0 0 26 20', 'aria-hidden': 'true' });
    svg.appendChild(svgEl('rect', { x: 0.5, y: 0.5, width: 25, height: 19, rx: 3, fill: 'none', stroke: '#9a9a9a' }));
    svg.appendChild(svgEl('line', { x1: 9, y1: 3.5, x2: 17, y2: 3.5, stroke: '#9a9a9a', 'stroke-width': 1.5, 'stroke-linecap': 'round' }));
    const nodes = typeof glyph === 'function' ? glyph() : glyph;
    if (nodes) {
        const list = Array.isArray(nodes) ? nodes : [nodes];
        for (const node of list) svg.appendChild(node);
    }
    return svg;
}

function restack() {
    for (let i = 0; i < minimized.length; i++) {
        minimized[i].style.bottom = `calc(${RESTORE_BASE + i * RESTORE_STEP}px + env(safe-area-inset-bottom, 0px))`;
    }
}

function lockScroll() {
    openCount += 1;
    if (openCount === 1) document.documentElement.classList.add('panel-open');
}

function unlockScroll() {
    openCount = Math.max(0, openCount - 1);
    if (openCount === 0) document.documentElement.classList.remove('panel-open');
}

export function createPanel(options) {
    const config = {
        width: 380,
        header: true,
        dismissible: true,
        ...options
    };
    if (!config.id) config.id = 'panel-title-' + (++idCounter);
    if (!Number.isFinite(config.width) || config.width <= 0) config.width = 380;

    let overlay = null;
    let panel = null;
    let titleEl = null;
    let backBtn = null;
    let closeButton = null;
    let restoreBtn = null;
    let focusEl = null;
    let previousFocus = null;
    let closing = false;
    let collapsed = false;
    let scenePushed = false;
    const screens = [];

    function focusTarget() {
        return focusEl || panel.querySelector('.panel-icon-btn') || panel.querySelector(FOCUSABLE);
    }

    function handlePointerDown(event) {
        if (event.target === overlay && config.dismissible) close();
    }

    function handleKeydown(event) {
        if (event.key === 'Escape') {
            event.preventDefault();
            event.stopPropagation();
            if (config.onEscape) config.onEscape(controller);
            else close();
            return;
        }
        if (event.key !== 'Tab') return;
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

    function close(result) {
        if (!overlay || closing) return;
        if (result === undefined && config.closeResult !== undefined) result = config.closeResult;
        closing = true;
        if (config.scene && scenePushed) {
            popScene(config.scene);
            scenePushed = false;
        }
        if (!config.quiet) playSfx('sfx_ui_close');
        overlay.classList.add('panel-leaving');
        const finish = () => {
            overlay.removeEventListener('pointerdown', handlePointerDown);
            overlay.removeEventListener('keydown', handleKeydown);
            overlay.remove();
            if (restoreBtn) {
                const index = minimized.indexOf(restoreBtn);
                if (index >= 0) minimized.splice(index, 1);
                restoreBtn.remove();
                restoreBtn = null;
                restack();
            }
            unlockScroll();
            if (previousFocus && document.contains(previousFocus)) previousFocus.focus({ preventScroll: true });
            previousFocus = null;
            overlay = null;
            panel = null;
            titleEl = null;
            backBtn = null;
            closeButton = null;
            const callback = config.onClose;
            if (callback) callback(result);
        };
        if (reducedMotion.matches) finish();
        else setTimeout(finish, EXIT_DURATION);
    }

    function collapse() {
        if (!overlay || closing || collapsed) return;
        collapsed = true;
        if (config.scene && scenePushed) {
            popScene(config.scene);
            scenePushed = false;
        }
        overlay.classList.add('panel-hidden');
        restoreBtn = el('button', 'panel-restore');
        restoreBtn.type = 'button';
        restoreBtn.setAttribute('aria-label', t('panel.restore'));
        restoreBtn.appendChild(miniIcon(config.glyph));
        restoreBtn.addEventListener('click', () => restore());
        minimized.push(restoreBtn);
        restack();
        document.body.appendChild(restoreBtn);
    }

    function restore() {
        if (!overlay || !collapsed) return;
        collapsed = false;
        if (config.scene && !scenePushed) {
            pushScene(config.scene);
            scenePushed = true;
        }
        overlay.classList.remove('panel-hidden');
        document.body.appendChild(overlay);
        const index = minimized.indexOf(restoreBtn);
        if (index >= 0) minimized.splice(index, 1);
        if (restoreBtn) {
            restoreBtn.remove();
            restoreBtn = null;
        }
        restack();
        const target = focusTarget();
        if (target) target.focus({ preventScroll: true });
        if (config.onRestore) config.onRestore(controller);
    }

    function buildGrab() {
        const grab = el('button', 'panel-grab');
        grab.type = 'button';
        grab.setAttribute('aria-label', t('panel.collapse'));
        grab.addEventListener('click', () => {
            collapse();
            if (config.onCollapse) config.onCollapse(controller);
        });
        return grab;
    }

    function buildHeader() {
        const header = el('header', 'panel-header');
        if (config.backHandler) {
            backBtn = el('button', 'panel-icon-btn', '‹');
            backBtn.type = 'button';
            backBtn.setAttribute('aria-label', t('panel.back'));
            backBtn.addEventListener('click', () => config.backHandler());
            header.appendChild(backBtn);
        }
        const heading = el('div', 'panel-heading');
        titleEl = el('div', 'panel-title', config.title);
        titleEl.id = config.id;
        heading.appendChild(titleEl);
        if (config.subtitle) heading.appendChild(el('div', 'panel-subtitle', config.subtitle));
        header.appendChild(heading);
        closeButton = el('button', 'panel-icon-btn', '×');
        closeButton.type = 'button';
        closeButton.setAttribute('aria-label', t('panel.close'));
        closeButton.addEventListener('click', () => close());
        header.appendChild(closeButton);
        return header;
    }

    function build() {
        overlay = el('div', 'panel-overlay panel-entering');
        panel = el('section', 'panel-panel');
        if (config.tone) panel.classList.add('panel-tone-' + config.tone);
        panel.setAttribute('role', config.kind === 'alert' ? 'alertdialog' : 'dialog');
        panel.setAttribute('aria-modal', 'true');
        panel.setAttribute('aria-labelledby', config.id);
        panel.style.setProperty('--panel-width', config.width + 'px');
        panel.appendChild(buildGrab());
        if (config.header) panel.appendChild(buildHeader());
        overlay.appendChild(panel);
        return overlay;
    }

    function open() {
        if (!overlay || overlay.parentNode || !document.body) return;
        previousFocus = document.activeElement;
        closing = false;
        collapsed = false;
        overlay.addEventListener('pointerdown', handlePointerDown);
        overlay.addEventListener('keydown', handleKeydown);
        document.body.appendChild(overlay);
        lockScroll();
        if (!document.getElementById(config.id)) {
            const firstTitle = panel.querySelector('.panel-title');
            if (firstTitle) firstTitle.id = config.id;
        }
        if (config.scene && !scenePushed) {
            pushScene(config.scene);
            scenePushed = true;
        }
        if (!config.quiet) playSfx('sfx_ui_open');
        requestAnimationFrame(() => {
            overlay.classList.remove('panel-entering');
            const target = focusTarget();
            if (target) target.focus({ preventScroll: true });
        });
    }

    function addScreen(screen) {
        screens.push(screen);
        panel.appendChild(screen);
    }

    function showScreen(screen) {
        for (const item of screens) item.hidden = item !== screen;
        if (backBtn) backBtn.hidden = screen === screens[0];
    }

    const controller = {
        open,
        close,
        collapse,
        restore,
        addScreen,
        showScreen,
        setTitle: value => {
            if (titleEl) titleEl.textContent = value;
        },
        getTitle: () => (titleEl ? titleEl.textContent : ''),
        setBackVisible: visible => {
            if (backBtn) backBtn.hidden = !visible;
        },
        focus: node => {
            focusEl = node;
        },
        get panel() { return panel; },
        get overlay() { return overlay; },
        get closeButton() { return closeButton; },
        isOpen: () => overlay !== null,
        isCollapsed: () => collapsed
    };
    build();
    return controller;
}