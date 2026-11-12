// client/js/game/notifications.js
const EXIT_DURATION = 160;
const MAX_VISIBLE = 3;
const TYPES = new Set(['info', 'success', 'error', 'warning']);
const DURATIONS = { info: 3200, success: 2800, warning: 4800, error: 6000 };

let container = null;
let active = [];
let nextId = 1;
let initialized = false;

const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');

function text(key, fallback) {
    return window.i18n?.t(key) || fallback;
}

function getMessage(message) {
    const value = typeof message === 'string' ? message : message?.message || message;
    return String(value || text('notifications.unknown_error', 'Неизвестная ошибка')).trim().slice(0, 500);
}

function init() {
    if (initialized) return;
    initialized = true;
    container = document.getElementById('notification-container');
    if (!container) {
        container = document.createElement('div');
        container.id = 'notification-container';
        document.body.appendChild(container);
    }
    container.setAttribute('role', 'region');
    container.setAttribute('aria-label', text('notifications.region', 'Уведомления'));
    document.addEventListener('visibilitychange', handleVisibility);
    window.addEventListener('pagehide', clear);
}

function handleVisibility() {
    active.forEach(item => (document.hidden ? pause(item) : resume(item)));
}

function createItem(message, type, options) {
    const el = document.createElement('article');
    el.className = `notification notification-${type}`;
    el.tabIndex = 0;
    el.setAttribute('role', type === 'error' ? 'alert' : 'status');
    el.setAttribute('aria-atomic', 'true');
    el.title = text('notifications.close', 'Закрыть уведомление');

    const description = document.createElement('p');
    description.className = 'notification-message';
    description.textContent = message;

    const count = document.createElement('span');
    count.className = 'notification-count';
    count.hidden = true;
    count.setAttribute('aria-hidden', 'true');

    el.append(description, count);

    const duration = options.duration ?? DURATIONS[type];
    const item = {
        id: nextId++, el, message, type, count, duration,
        key: options.key || `${type}:${message}`,
        remaining: duration,
        duplicates: 1,
        startedAt: 0,
        timer: null,
        removeTimer: null,
        paused: false,
        closed: false,
        pointerId: null,
        pointerStart: 0,
        pointerOffset: 0,
        pointerMoved: false,
        swiped: false
    };

    el.addEventListener('click', () => {
        if (item.swiped) { item.swiped = false; return; }
        dismiss(item);
    });
    el.addEventListener('pointerenter', event => {
        if (event.pointerType === 'mouse') pause(item);
    });
    el.addEventListener('pointerleave', event => {
        if (event.pointerType === 'mouse' && item.pointerId === null) resume(item);
    });
    el.addEventListener('focusin', () => pause(item));
    el.addEventListener('focusout', () => resume(item));
    el.addEventListener('pointerdown', event => startSwipe(item, event));
    el.addEventListener('pointermove', event => moveSwipe(item, event));
    el.addEventListener('pointerup', event => endSwipe(item, event));
    el.addEventListener('pointercancel', event => cancelSwipe(item, event));
    el.addEventListener('keydown', event => {
        if (event.key === 'Escape' || event.key === 'Enter' || event.key === ' ') {
            event.preventDefault();
            dismiss(item);
        }
    });

    return item;
}

function render(item) {
    active.push(item);
    container.appendChild(item.el);
    item.el.classList.add('notification-entering');
    requestAnimationFrame(() => item.el.classList.remove('notification-entering'));
    if (document.hidden) pause(item);
    else startTimer(item);
    while (active.length > MAX_VISIBLE) dismiss(active[0], true);
}

function startTimer(item) {
    if (item.duration === 0 || item.closed || item.paused || document.hidden) return;
    clearTimeout(item.timer);
    item.startedAt = performance.now();
    item.timer = window.setTimeout(() => dismiss(item), item.remaining);
}

function pause(item) {
    if (item.closed || item.paused || item.duration === 0) return;
    item.paused = true;
    clearTimeout(item.timer);
    if (item.startedAt) {
        item.remaining = Math.max(0, item.remaining - (performance.now() - item.startedAt));
    }
}

function resume(item) {
    if (item.closed || !item.paused || document.hidden || item.pointerId !== null) return;
    if (item.el.matches(':focus-within')) return;
    item.paused = false;
    if (item.remaining <= 0) dismiss(item);
    else startTimer(item);
}

function dismiss(item, immediate = false) {
    if (!item || item.closed) return;
    item.closed = true;
    clearTimeout(item.timer);
    clearTimeout(item.removeTimer);
    item.el.classList.remove('notification-dragging');
    item.el.classList.add('notification-leaving');
    item.el.style.removeProperty('transform');
    item.el.style.removeProperty('opacity');
    active = active.filter(entry => entry !== item);

    if (immediate || reducedMotion.matches) item.el.remove();
    else item.removeTimer = window.setTimeout(() => item.el.remove(), EXIT_DURATION);
}

function startSwipe(item, event) {
    if (event.button !== 0) return;
    item.pointerId = event.pointerId;
    item.pointerStart = event.clientX;
    item.pointerOffset = 0;
    item.pointerMoved = false;
    item.swiped = false;
    pause(item);
}

function moveSwipe(item, event) {
    if (item.pointerId !== event.pointerId) return;
    item.pointerOffset = event.clientX - item.pointerStart;
    if (!item.pointerMoved && Math.abs(item.pointerOffset) > 6) {
        item.pointerMoved = true;
        item.el.setPointerCapture(event.pointerId);
        item.el.classList.add('notification-dragging');
    }
    if (!item.pointerMoved) return;
    item.el.style.transform = `translate3d(${item.pointerOffset}px, 0, 0)`;
    item.el.style.opacity = String(Math.max(0.25, 1 - Math.abs(item.pointerOffset) / item.el.offsetWidth));
}

function endSwipe(item, event) {
    if (item.pointerId !== event.pointerId) return;
    const shouldDismiss = Math.abs(item.pointerOffset) > Math.min(80, item.el.offsetWidth * 0.3);
    item.swiped = item.pointerMoved;
    resetSwipe(item);
    if (shouldDismiss) dismiss(item);
    else resume(item);
}

function cancelSwipe(item, event) {
    if (item.pointerId !== event.pointerId) return;
    resetSwipe(item);
    resume(item);
}

function resetSwipe(item) {
    item.pointerId = null;
    item.el.classList.remove('notification-dragging');
    item.el.style.removeProperty('transform');
    item.el.style.removeProperty('opacity');
}

function showNotification(message, type = 'info', options = {}) {
    init();
    if (!container) return null;
    if (typeof type === 'object') {
        options = type;
        type = options.type || 'info';
    }
    if (!TYPES.has(type)) type = 'info';

    const normalizedMessage = getMessage(message);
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

    const item = createItem(normalizedMessage, type, options);
    render(item);
    return item.id;
}

function dismissNotification(id) {
    dismiss(active.find(item => item.id === id));
}

function clear() {
    [...active].forEach(item => dismiss(item, true));
    active = [];
}

export { showNotification, dismissNotification, clear };