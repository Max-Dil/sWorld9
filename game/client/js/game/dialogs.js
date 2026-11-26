// client/js/game/dialogs.js
import { appendEnergyCost, createPanel, el, svgEl, t } from '/js/game/panels.js';
import { playSfx } from '/js/game/audio.js';

const MAX_TEXT = 1000;
const TONES = new Set(['info', 'success', 'warning', 'danger']);
const TONE_COLORS = { info: '#7cc4ff', success: '#6fd08c', warning: '#f0b35a', danger: '#e06a6a' };

const queue = [];
let current = null;
let idCounter = 1;

function clean(value, limit = MAX_TEXT) {
    if (value === undefined || value === null) return '';
    return String(value).trim().slice(0, limit);
}

function toneGlyph(tone) {
    const color = TONE_COLORS[tone] || TONE_COLORS.info;
    return [
        svgEl('rect', { x: 3.5, y: 6.5, width: 19, height: 2.2, rx: 1, fill: '#e8e8e8' }),
        svgEl('rect', { x: 3.5, y: 10.5, width: 14, height: 1.6, rx: 0.8, fill: '#6f6f6f' }),
        svgEl('rect', { x: 3.5, y: 15, width: 8.5, height: 3, rx: 1, fill: '#565656' }),
        svgEl('rect', { x: 14, y: 15, width: 8.5, height: 3, rx: 1, fill: color })
    ];
}

function next() {
    if (!queue.length) return;
    if (current && !current.isCollapsed()) return;
    const { config, resolve } = queue.shift();
    const id = idCounter++;
    const dismissResult = config.kind === 'confirm' ? false : config.kind === 'prompt' ? null : undefined;
    let ctrl = null;
    const finish = result => ctrl.close(result);

    ctrl = createPanel({
        width: 420,
        tone: config.tone,
        kind: config.kind,
        header: false,
        quiet: true,
        id: `dialog-title-${id}`,
        dismissible: config.dismissible,
        glyph: () => toneGlyph(config.tone),
        onCollapse: () => next(),
        onEscape: () => {
            if (!config.dismissible) return;
            playSfx('sfx_cancel');
            finish(dismissResult);
        },
        closeResult: dismissResult,
        onClose: result => {
            if (current === ctrl) current = null;
            resolve(result);
            next();
        }
    });
    const panel = ctrl.panel;

    const header = el('header', 'dialog-header');
    const title = el('h2', 'dialog-title', config.title || t(`dialog.title_${config.tone}`));
    title.id = `dialog-title-${id}`;
    header.appendChild(title);
    panel.appendChild(header);

    const body = el('div', 'dialog-body');
    if (config.message) {
        const message = el('p', 'dialog-message', config.message);
        message.id = `dialog-message-${id}`;
        panel.setAttribute('aria-describedby', message.id);
        body.appendChild(message);
    }
    if (config.icon) {
        const iconWrap = el('div', 'dialog-icon');
        iconWrap.appendChild(config.icon);
        body.appendChild(iconWrap);
    }
    if (config.rows.length) {
        const list = el('dl', 'dialog-rows');
        for (const row of config.rows) {
            if (!row || row.value === undefined || row.value === null) continue;
            const item = el('div', `dialog-row${row.accent ? ' dialog-row-accent' : ''}`);
            item.append(
                el('dt', 'dialog-row-label', clean(row.label, 80)),
                el('dd', 'dialog-row-value', clean(row.value, 80))
            );
            list.appendChild(item);
        }
        if (list.childElementCount) body.appendChild(list);
    }

    let input = null;
    let error = null;
    if (config.kind === 'prompt') {
        input = el('input', 'dialog-input');
        input.type = 'text';
        input.value = config.value;
        input.maxLength = config.maxLength;
        input.placeholder = config.placeholder;
        input.autocomplete = 'off';
        input.setAttribute('aria-label', config.title || config.message);
        error = el('p', 'dialog-error');
        error.setAttribute('role', 'alert');
        error.hidden = true;
        body.append(input, error);
    }
    panel.appendChild(body);

    const actions = el('footer', 'dialog-actions');
    let cancelButton = null;
    if (config.kind !== 'alert') {
        cancelButton = el('button', 'dialog-button dialog-button-secondary', config.cancelText);
        cancelButton.type = 'button';
        actions.appendChild(cancelButton);
    }
    const confirmButton = el('button', `dialog-button dialog-button-primary dialog-button-${config.tone}`, config.confirmText);
    confirmButton.type = 'button';
    if (config.cost) appendEnergyCost(confirmButton, config.cost);
    actions.appendChild(confirmButton);
    panel.appendChild(actions);

    const submit = () => {
        if (!input) {
            playSfx(config.tone === 'danger' ? 'sfx_confirm_heavy' : 'sfx_ui_confirm');
            finish(config.kind === 'confirm' ? true : undefined);
            return;
        }
        const value = input.value.trim();
        const problem = config.validate ? config.validate(value) : null;
        if (problem) {
            playSfx('sfx_error');
            error.textContent = clean(problem, 200);
            error.hidden = false;
            input.setAttribute('aria-invalid', 'true');
            input.focus();
            return;
        }
        playSfx('sfx_ui_confirm');
        finish(value);
    };

    confirmButton.addEventListener('click', submit);
    if (cancelButton) cancelButton.addEventListener('click', () => {
        playSfx('sfx_cancel');
        finish(dismissResult);
    });
    if (input) {
        input.addEventListener('input', () => {
            error.hidden = true;
            input.removeAttribute('aria-invalid');
        });
        input.addEventListener('keydown', event => {
            if (event.key === 'Enter') {
                event.preventDefault();
                submit();
            }
        });
    }

    current = ctrl;
    ctrl.focus(input || confirmButton);
    playSfx('sfx_ui_open');
    ctrl.open();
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
        confirmText: clean(source.confirmText, 40) || t(kind === 'confirm' ? 'dialog.confirm' : 'dialog.ok'),
        cancelText: clean(source.cancelText, 40) || t('dialog.cancel'),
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