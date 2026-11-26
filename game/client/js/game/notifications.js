// client/js/game/notifications.js
import { t as text } from '/js/game/panels.js';
import { playSfx } from '/js/game/audio.js';

const EXIT_DURATION = 160;
const MAX_VISIBLE = 3;
const TYPES = new Set(['info', 'success', 'error', 'warning']);
const DURATIONS = { info: 3200, success: 2800, warning: 4800, error: 6000 };
const SOUNDS = { info: 'sfx_info', success: 'sfx_success', warning: 'sfx_warning', error: 'sfx_error' };
const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');

let container = null;
let active = [];
let nextId = 1;

function startTimer(item) {
    if (item.duration === 0 || item.closed || item.paused || document.hidden) return;
    clearTimeout(item.timer);
    item.startedAt = performance.now();
    item.timer = window.setTimeout(() => dismissNotification(item.id), item.remaining);
}

function pauseItem(item) {
    if (item.closed || item.paused || item.duration === 0) return;
    item.paused = true;
    clearTimeout(item.timer);
    if (item.startedAt) {
        item.remaining = Math.max(0, item.remaining - (performance.now() - item.startedAt));
    }
}

function resumeItem(item) {
    if (item.closed || !item.paused || document.hidden || item.pointerId !== null) return;
    if (item.el.matches(':focus-within')) return;
    item.paused = false;
    if (item.remaining <= 0) dismissNotification(item.id);
    else startTimer(item);
}

function dismissNotification(id) {
    const item = active.find(entry => entry.id === id);
    if (!item || item.closed) return;
    item.closed = true;
    clearTimeout(item.timer);
    clearTimeout(item.removeTimer);
    item.el.classList.remove('notification-dragging');
    item.el.classList.add('notification-leaving');
    item.el.style.removeProperty('transform');
    item.el.style.removeProperty('opacity');
    active = active.filter(entry => entry !== item);
    if (reducedMotion.matches) item.el.remove();
    else item.removeTimer = window.setTimeout(() => item.el.remove(), EXIT_DURATION);
}

function clear() {
    for (const item of [...active]) {
        item.closed = true;
        clearTimeout(item.timer);
        clearTimeout(item.removeTimer);
        item.el.remove();
    }
    active = [];
}

function showNotification(message, type = 'info', options = {}) {
    if (!container) {
        container = document.getElementById('notification-container');
        if (!container) {
            container = document.createElement('div');
            container.id = 'notification-container';
            document.body.appendChild(container);
        }
        container.setAttribute('role', 'region');
        container.setAttribute('aria-label', text('notifications.region'));
        document.addEventListener('visibilitychange', () => {
            for (const item of active) {
                if (document.hidden) pauseItem(item);
                else resumeItem(item);
            }
        });
        window.addEventListener('pagehide', clear);
    }
    if (typeof type === 'object') {
        options = type;
        type = options.type || 'info';
    }
    if (!TYPES.has(type)) type = 'info';

    const value = typeof message === 'string' ? message : message?.message || message;
    const normalizedMessage = String(value || text('notifications.unknown_error')).trim().slice(0, 500);
    const key = options.key || `${type}:${normalizedMessage}`;
    const existing = active.find(item => item.key === key && !item.closed);

    if (existing) {
        existing.duplicates += 1;
        existing.count.textContent = `×${existing.duplicates}`;
        existing.count.hidden = false;
        existing.remaining = options.duration ?? existing.duration;
        if (!existing.paused) startTimer(existing);
        existing.el.classList.remove('notification-updated');
        requestAnimationFrame(() => existing.el.classList.add('notification-updated'));
        return existing.id;
    }

    const el = document.createElement('article');
    el.className = `notification notification-${type}`;
    el.tabIndex = 0;
    el.setAttribute('role', type === 'error' ? 'alert' : 'status');
    el.setAttribute('aria-atomic', 'true');
    el.title = text('notifications.close');

    const description = document.createElement('p');
    description.className = 'notification-message';
    description.textContent = normalizedMessage;

    const count = document.createElement('span');
    count.className = 'notification-count';
    count.hidden = true;
    count.setAttribute('aria-hidden', 'true');

    el.append(description, count);

    const duration = options.duration ?? DURATIONS[type];
    const item = {
        id: nextId++, el, message: normalizedMessage, type, count, duration,
        key, remaining: duration, duplicates: 1, startedAt: 0, timer: null,
        removeTimer: null, paused: false, closed: false, pointerId: null,
        pointerStart: 0, pointerOffset: 0, pointerMoved: false, swiped: false
    };

    const resetSwipe = () => {
        item.pointerId = null;
        el.classList.remove('notification-dragging');
        el.style.removeProperty('transform');
        el.style.removeProperty('opacity');
    };

    el.addEventListener('click', () => {
        if (item.swiped) { item.swiped = false; return; }
        dismissNotification(item.id);
    });
    el.addEventListener('pointerenter', event => {
        if (event.pointerType === 'mouse') pauseItem(item);
    });
    el.addEventListener('pointerleave', event => {
        if (event.pointerType === 'mouse' && item.pointerId === null) resumeItem(item);
    });
    el.addEventListener('focusin', () => pauseItem(item));
    el.addEventListener('focusout', () => resumeItem(item));
    el.addEventListener('keydown', event => {
        if (event.key === 'Escape' || event.key === 'Enter' || event.key === ' ') {
            event.preventDefault();
            dismissNotification(item.id);
        }
    });
    el.addEventListener('pointerdown', event => {
        if (event.button !== 0) return;
        item.pointerId = event.pointerId;
        item.pointerStart = event.clientX;
        item.pointerOffset = 0;
        item.pointerMoved = false;
        item.swiped = false;
        pauseItem(item);
    });
    el.addEventListener('pointermove', event => {
        if (item.pointerId !== event.pointerId) return;
        item.pointerOffset = event.clientX - item.pointerStart;
        if (!item.pointerMoved && Math.abs(item.pointerOffset) > 6) {
            item.pointerMoved = true;
            el.setPointerCapture(event.pointerId);
            el.classList.add('notification-dragging');
        }
        if (!item.pointerMoved) return;
        el.style.transform = `translate3d(${item.pointerOffset}px, 0, 0)`;
        el.style.opacity = String(Math.max(0.25, 1 - Math.abs(item.pointerOffset) / el.offsetWidth));
    });
    el.addEventListener('pointerup', event => {
        if (item.pointerId !== event.pointerId) return;
        const shouldDismiss = Math.abs(item.pointerOffset) > Math.min(80, el.offsetWidth * 0.3);
        item.swiped = item.pointerMoved;
        resetSwipe();
        if (shouldDismiss) dismissNotification(item.id);
        else resumeItem(item);
    });
    el.addEventListener('pointercancel', event => {
        if (item.pointerId !== event.pointerId) return;
        resetSwipe();
        resumeItem(item);
    });

    active.push(item);
    container.appendChild(el);
    el.classList.add('notification-entering');
    requestAnimationFrame(() => el.classList.remove('notification-entering'));
    if (!options.silent) playSfx(SOUNDS[type]);
    if (document.hidden) pauseItem(item);
    else startTimer(item);
    while (active.length > MAX_VISIBLE) {
        const overflow = active.shift();
        overflow.closed = true;
        clearTimeout(overflow.timer);
        overflow.el.remove();
    }
    return item.id;
}

export { showNotification, dismissNotification, clear };