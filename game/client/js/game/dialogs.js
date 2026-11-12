// client/js/game/dialogs.js
const EXIT_DURATION = 180;
const FOCUSABLE = 'button:not([disabled]), input:not([disabled]), [tabindex]:not([tabindex="-1"])';
const TONES = new Set(['info', 'success', 'warning', 'danger']);
const MAX_TEXT = 1000;

const queue = [];
let current = null;
let idCounter = 1;

const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');

function t(key, params) {
    return window.i18n ? window.i18n.t(key, params) : key;
}

function clean(value, limit = MAX_TEXT) {
    if (value === undefined || value === null) return '';
    return String(value).trim().slice(0, limit);
}

function element(tag, className, content) {
    const el = document.createElement(tag);
    if (className) el.className = className;
    if (content !== undefined) el.textContent = content;
    return el;
}

function normalize(kind, options) {
    const source = typeof options === 'string' ? { message: options } : options || {};
    const tone = TONES.has(source.tone) ? source.tone : 'info';
    return {
        kind,
        tone,
        title: clean(source.title, 120),
        message: clean(source.message),
        rows: Array.isArray(source.rows) ? source.rows.slice(0, 8) : [],
        confirmText: clean(source.confirmText, 40) || t(kind === 'confirm' ? 'dialog.confirm' : 'dialog.ok'),
        cancelText: clean(source.cancelText, 40) || t('dialog.cancel'),
        placeholder: clean(source.placeholder, 120),
        value: clean(source.value, 200),
        maxLength: Math.min(Math.max(Number(source.maxLength) || 100, 1), 500),
        validate: typeof source.validate === 'function' ? source.validate : null,
        dismissible: source.dismissible !== false
    };
}

function buildRows(rows) {
    const list = element('dl', 'dialog-rows');
    rows.forEach(row => {
        if (!row || row.value === undefined || row.value === null) return;
        const item = element('div', `dialog-row${row.accent ? ' dialog-row-accent' : ''}`);
        item.append(element('dt', 'dialog-row-label', clean(row.label, 80)), element('dd', 'dialog-row-value', clean(row.value, 80)));
        list.appendChild(item);
    });
    return list.childElementCount ? list : null;
}

function createDialog(config, finish) {
    const id = idCounter++;
    const overlay = element('div', 'dialog-overlay dialog-entering');
    const panel = element('section', `dialog dialog-${config.tone}`);
    panel.setAttribute('role', config.kind === 'alert' ? 'alertdialog' : 'dialog');
    panel.setAttribute('aria-modal', 'true');
    panel.setAttribute('aria-labelledby', `dialog-title-${id}`);

    const header = element('header', 'dialog-header');
    header.append(element('span', 'dialog-badge'));
    const title = element('h2', 'dialog-title', config.title || t(`dialog.title_${config.tone}`));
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
    const rows = buildRows(config.rows);
    if (rows) body.appendChild(rows);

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

    return { overlay, focusTarget: input || confirmButton, dismiss };
}

function close(entry, result) {
    if (!entry || entry.closed) return;
    entry.closed = true;
    const { overlay, previousFocus, resolve } = entry;
    overlay.classList.add('dialog-leaving');
    const remove = () => {
        overlay.remove();
        if (!document.querySelector('.dialog-overlay')) document.documentElement.classList.remove('dialog-open');
        if (previousFocus && document.contains(previousFocus)) previousFocus.focus({ preventScroll: true });
        current = null;
        resolve(result);
        next();
    };
    if (reducedMotion.matches) {
        remove();
    } else {
        setTimeout(remove, EXIT_DURATION);
    }
}

function next() {
    if (current || !queue.length) return;
    const { config, resolve } = queue.shift();
    const entry = { closed: false, resolve, previousFocus: document.activeElement, overlay: null };
    const { overlay, focusTarget } = createDialog(config, result => close(entry, result));
    entry.overlay = overlay;
    current = entry;
    document.body.appendChild(overlay);
    document.documentElement.classList.add('dialog-open');
    requestAnimationFrame(() => {
        overlay.classList.remove('dialog-entering');
        focusTarget.focus({ preventScroll: true });
    });
}

function open(kind, options) {
    return new Promise(resolve => {
        queue.push({ config: normalize(kind, options), resolve });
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