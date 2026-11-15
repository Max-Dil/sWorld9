// client/js/game/dialogs.js
const EXIT_DURATION = 180;
const MAX_TEXT = 1000;
const FOCUSABLE = 'button:not([disabled]), input:not([disabled]), [tabindex]:not([tabindex="-1"])';
const TONES = new Set(['info', 'success', 'warning', 'danger']);
const TONE_COLORS = { info: '#7cc4ff', success: '#6fd08c', warning: '#f0b35a', danger: '#e06a6a' };
const SVG_NS = 'http://www.w3.org/2000/svg';

const queue = [];
const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');

let current = null;
let idCounter = 1;
let restoreBtn = null;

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

function appendEnergyCost(button, amount) {
    const badge = element('span', 'dialog-cost');
    badge.appendChild(document.createTextNode(String(amount)));
    const icon = document.createElement('img');
    icon.src = 'res/images/other/lightning.png';
    icon.alt = '';
    icon.draggable = false;
    badge.appendChild(icon);
    button.appendChild(badge);
}

function buildMiniIcon(tone) {
    const color = TONE_COLORS[tone] || TONE_COLORS.info;
    const svg = svgElement('svg', { viewBox: '0 0 26 20', 'aria-hidden': 'true' });
    svg.appendChild(svgElement('rect', { x: 0.5, y: 0.5, width: 25, height: 19, rx: 3, fill: 'none', stroke: '#9a9a9a' }));
    svg.appendChild(svgElement('line', { x1: 9, y1: 3.5, x2: 17, y2: 3.5, stroke: '#9a9a9a', 'stroke-width': 1.5, 'stroke-linecap': 'round' }));
    svg.appendChild(svgElement('rect', { x: 3.5, y: 6.5, width: 19, height: 2.2, rx: 1, fill: '#e8e8e8' }));
    svg.appendChild(svgElement('rect', { x: 3.5, y: 10.5, width: 14, height: 1.6, rx: 0.8, fill: '#6f6f6f' }));
    svg.appendChild(svgElement('rect', { x: 3.5, y: 15, width: 8.5, height: 3, rx: 1, fill: '#565656' }));
    svg.appendChild(svgElement('rect', { x: 14, y: 15, width: 8.5, height: 3, rx: 1, fill: color }));
    return svg;
}

function clean(value, limit = MAX_TEXT) {
    if (value === undefined || value === null) return '';
    return String(value).trim().slice(0, limit);
}

function collapseDialog(entry) {
    if (!entry || entry.closed || !entry.overlay || restoreBtn) return;
    entry.overlay.classList.add('dialog-hidden');
    restoreBtn = element('button', 'dialog-restore');
    restoreBtn.type = 'button';
    restoreBtn.setAttribute('aria-label', text('dialog.restore'));
    restoreBtn.appendChild(buildMiniIcon(entry.config.tone));
    restoreBtn.addEventListener('click', () => restoreDialog(entry));
    document.body.appendChild(restoreBtn);
}

function restoreDialog(entry) {
    if (!entry || entry.closed || !restoreBtn) return;
    entry.overlay.classList.remove('dialog-hidden');
    restoreBtn.remove();
    restoreBtn = null;
    const focusable = entry.overlay.querySelector(FOCUSABLE);
    if (focusable) focusable.focus({ preventScroll: true });
}

function close(entry, result) {
    if (!entry || entry.closed) return;
    entry.closed = true;
    const overlay = entry.overlay;
    overlay.classList.add('dialog-leaving');
    const finish = () => {
        overlay.remove();
        if (!document.querySelector('.dialog-overlay')) document.documentElement.classList.remove('dialog-open');
        if (restoreBtn) {
            restoreBtn.remove();
            restoreBtn = null;
        }
        if (entry.previousFocus && document.contains(entry.previousFocus)) {
            entry.previousFocus.focus({ preventScroll: true });
        }
        current = null;
        entry.resolve(result);
        next();
    };
    if (reducedMotion.matches) finish();
    else setTimeout(finish, EXIT_DURATION);
}

function next() {
    if (current || !queue.length) return;
    const { config, resolve } = queue.shift();
    const id = idCounter++;
    const entry = { closed: false, resolve, previousFocus: document.activeElement, overlay: null, config };
    const finish = result => close(entry, result);

    const overlay = element('div', 'dialog-overlay dialog-entering');
    const panel = element('section', `dialog dialog-${config.tone}`);
    panel.setAttribute('role', config.kind === 'alert' ? 'alertdialog' : 'dialog');
    panel.setAttribute('aria-modal', 'true');
    panel.setAttribute('aria-labelledby', `dialog-title-${id}`);

    const grab = element('button', 'dialog-grab');
    grab.type = 'button';
    grab.setAttribute('aria-label', text('dialog.collapse'));
    grab.addEventListener('click', () => collapseDialog(entry));
    panel.appendChild(grab);

    const header = element('header', 'dialog-header');
    const title = element('h2', 'dialog-title', config.title || text(`dialog.title_${config.tone}`));
    title.id = `dialog-title-${id}`;
    header.appendChild(title);
    panel.appendChild(header);

    const body = element('div', 'dialog-body');
    if (config.message) {
        const message = element('p', 'dialog-message', config.message);
        message.id = `dialog-message-${id}`;
        panel.setAttribute('aria-describedby', message.id);
        body.appendChild(message);
    }
    if (config.icon) {
        const iconWrap = element('div', 'dialog-icon');
        iconWrap.appendChild(config.icon);
        body.appendChild(iconWrap);
    }
    if (config.rows.length) {
        const list = element('dl', 'dialog-rows');
        for (const row of config.rows) {
            if (!row || row.value === undefined || row.value === null) continue;
            const item = element('div', `dialog-row${row.accent ? ' dialog-row-accent' : ''}`);
            item.append(
                element('dt', 'dialog-row-label', clean(row.label, 80)),
                element('dd', 'dialog-row-value', clean(row.value, 80))
            );
            list.appendChild(item);
        }
        if (list.childElementCount) body.appendChild(list);
    }

    let input = null;
    let error = null;
    if (config.kind === 'prompt') {
        input = element('input', 'dialog-input');
        input.type = 'text';
        input.value = config.value;
        input.maxLength = config.maxLength;
        input.placeholder = config.placeholder;
        input.autocomplete = 'off';
        input.setAttribute('aria-label', config.title || config.message);
        error = element('p', 'dialog-error');
        error.setAttribute('role', 'alert');
        error.hidden = true;
        body.append(input, error);
    }
    panel.appendChild(body);

    const actions = element('footer', 'dialog-actions');
    let cancelButton = null;
    if (config.kind !== 'alert') {
        cancelButton = element('button', 'dialog-button dialog-button-secondary', config.cancelText);
        cancelButton.type = 'button';
        actions.appendChild(cancelButton);
    }
    const confirmButton = element('button', `dialog-button dialog-button-primary dialog-button-${config.tone}`, config.confirmText);
    confirmButton.type = 'button';
    if (config.cost) appendEnergyCost(confirmButton, config.cost);
    actions.appendChild(confirmButton);
    panel.appendChild(actions);
    overlay.appendChild(panel);

    const submit = () => {
        if (!input) {
            finish(config.kind === 'confirm' ? true : undefined);
            return;
        }
        const value = input.value.trim();
        const problem = config.validate ? config.validate(value) : null;
        if (problem) {
            error.textContent = clean(problem, 200);
            error.hidden = false;
            input.setAttribute('aria-invalid', 'true');
            input.focus();
            return;
        }
        finish(value);
    };
    const dismiss = () => {
        finish(config.kind === 'confirm' ? false : config.kind === 'prompt' ? null : undefined);
    };

    confirmButton.addEventListener('click', submit);
    if (cancelButton) cancelButton.addEventListener('click', dismiss);
    if (input) {
        input.addEventListener('input', () => {
            error.hidden = true;
            input.removeAttribute('aria-invalid');
        });
    }

    overlay.addEventListener('pointerdown', event => {
        if (event.target === overlay && config.dismissible) dismiss();
    });

    overlay.addEventListener('keydown', event => {
        if (event.key === 'Escape' && config.dismissible) {
            event.preventDefault();
            event.stopPropagation();
            dismiss();
            return;
        }
        if (event.key === 'Enter' && event.target === input) {
            event.preventDefault();
            submit();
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
    });

    entry.overlay = overlay;
    current = entry;
    document.body.appendChild(overlay);
    document.documentElement.classList.add('dialog-open');
    requestAnimationFrame(() => {
        overlay.classList.remove('dialog-entering');
        (input || confirmButton).focus({ preventScroll: true });
    });
}

function open(kind, options) {
    const source = typeof options === 'string' ? { message: options } : options || {};
    const tone = TONES.has(source.tone) ? source.tone : 'info';
    const config = {
        kind,
        tone,
        title: clean(source.title, 120),
        message: clean(source.message),
        rows: Array.isArray(source.rows) ? source.rows.slice(0, 8) : [],
        icon: source.icon instanceof Node ? source.icon : null,
        cost: Number(source.cost) > 0 ? Number(source.cost) : null,
        confirmText: clean(source.confirmText, 40) || text(kind === 'confirm' ? 'dialog.confirm' : 'dialog.ok'),
        cancelText: clean(source.cancelText, 40) || text('dialog.cancel'),
        placeholder: clean(source.placeholder, 120),
        value: clean(source.value, 200),
        maxLength: Math.min(Math.max(Number(source.maxLength) || 100, 1), 500),
        validate: typeof source.validate === 'function' ? source.validate : null,
        dismissible: source.dismissible !== false
    };
    return new Promise(resolve => {
        queue.push({ config, resolve });
        next();
    });
}

export const dialogs = {
    confirm: options => open('confirm', options),
    alert: options => open('alert', options),
    prompt: options => open('prompt', options),
    isOpen: () => current !== null
};

export function replaceNativeDialogs() {
    window.alert = message => {
        dialogs.alert({ message });
    };
}