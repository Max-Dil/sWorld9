// client/js/game/cell_info.js
import { dialogs } from '/js/game/dialogs.js';
import { showNotification } from '/js/game/notifications.js';
import { sendCallbackMessage, sendMessage } from '/js/game/websockets.js';

const EXIT_DURATION = 180;
const NEUTRAL_COLOR = '#555';
const FOCUSABLE = 'button:not([disabled])';
const SVG_NS = 'http://www.w3.org/2000/svg';

const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');

let overlay = null;
let panel = null;
let mainScreen = null;
let infoScreen = null;
let focusTarget = null;
let previousFocus = null;
let restoreBtn = null;
let closing = false;
let collapsed = false;
let cellData = null;
let cellX = 0;
let cellY = 0;
let destroyBtn = null;
let timerLabel = null;
let timerSeconds = 0;
let timerInterval = null;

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

function buildMiniIcon(cell) {
    const svg = svgElement('svg', { viewBox: '0 0 26 20', 'aria-hidden': 'true' });
    svg.appendChild(svgElement('rect', { x: 0.5, y: 0.5, width: 25, height: 19, rx: 3, fill: 'none', stroke: '#9a9a9a' }));
    svg.appendChild(svgElement('line', { x1: 9, y1: 3.5, x2: 17, y2: 3.5, stroke: '#9a9a9a', 'stroke-width': 1.5, 'stroke-linecap': 'round' }));
    if (cell.build_image) {
        svg.appendChild(svgElement('image', { href: cell.build_image.src, x: 3, y: 6.5, width: 7, height: 7 }));
    } else {
        svg.appendChild(svgElement('rect', { x: 3, y: 6.5, width: 7, height: 7, rx: 1.5, fill: cell.color || NEUTRAL_COLOR }));
    }
    if (cell.unit_image) {
        svg.appendChild(svgElement('image', { href: cell.unit_image.src, x: 6.5, y: 10, width: 6, height: 6 }));
    }
    svg.appendChild(svgElement('rect', { x: 12.5, y: 7.5, width: 10, height: 1.6, rx: 0.8, fill: '#6f6f6f' }));
    svg.appendChild(svgElement('rect', { x: 12.5, y: 10.5, width: 10, height: 1.6, rx: 0.8, fill: '#474747' }));
    svg.appendChild(svgElement('rect', { x: 3, y: 16, width: 9.5, height: 2.6, rx: 1, fill: '#565656' }));
    svg.appendChild(svgElement('rect', { x: 13.5, y: 16, width: 9.5, height: 2.6, rx: 1, fill: '#3d3d3d' }));
    return svg;
}

function buildTile(cell) {
    const tile = element('div', 'ci-tile');
    if (cell.build_image) {
        const img = document.createElement('img');
        img.src = cell.build_image.src;
        img.alt = '';
        img.draggable = false;
        tile.appendChild(img);
    } else {
        const fill = element('div', 'ci-cell-fill');
        fill.style.background = cell.color || NEUTRAL_COLOR;
        tile.appendChild(fill);
    }
    if (cell.unit_image) {
        const unit = document.createElement('img');
        unit.className = 'ci-tile-unit';
        unit.src = cell.unit_image.src;
        unit.alt = '';
        unit.draggable = false;
        tile.appendChild(unit);
    }
    return tile;
}

function showScreen(screen) {
    if (!mainScreen || !infoScreen) return;
    mainScreen.hidden = screen !== mainScreen;
    infoScreen.hidden = screen !== infoScreen;
}

function restore() {
    if (!overlay || !collapsed) return;
    collapsed = false;
    overlay.classList.remove('ci-hidden');
    if (restoreBtn) {
        restoreBtn.remove();
        restoreBtn = null;
    }
    if (focusTarget) focusTarget.focus({ preventScroll: true });
}

function collapse() {
    if (!overlay || closing || collapsed) return;
    collapsed = true;
    overlay.classList.add('ci-hidden');
    restoreBtn = element('button', 'ci-restore');
    restoreBtn.type = 'button';
    restoreBtn.setAttribute('aria-label', text('cell.restore'));
    restoreBtn.appendChild(buildMiniIcon(cellData || {}));
    restoreBtn.addEventListener('click', restore);
    document.body.appendChild(restoreBtn);
}

function close() {
    if (!overlay || closing) return;
    closing = true;
    overlay.classList.add('ci-leaving');
    const finish = () => {
        overlay.removeEventListener('pointerdown', handlePointerDown);
        overlay.removeEventListener('keydown', handleKeydown);
        overlay.remove();
        document.documentElement.classList.remove('ci-open');
        overlay = null;
        panel = null;
        mainScreen = null;
        infoScreen = null;
        focusTarget = null;
        cellData = null;
        stopTimer();
        destroyBtn = null;
        timerLabel = null;
        timerSeconds = 0;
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

function buildResourceRow(label, value) {
    const row = element('div', 'ci-row');
    row.append(
        element('span', 'ci-row-label', label),
        element('span', 'ci-row-value', String(value))
    );
    return row;
}

function buildResources(cell) {
    const block = element('div');
    block.appendChild(element('div', 'ci-label', text('cell.resources')));
    block.appendChild(buildResourceRow(text('cell.wood'), cell.wood ?? 0));
    block.appendChild(buildResourceRow(text('cell.stone'), cell.stone ?? 0));
    block.appendChild(buildResourceRow(text('cell.iron'), cell.iron ?? 0));
    block.appendChild(buildResourceRow(text('cell.gold'), cell.gold ?? 0));
    return block;
}

function formatTimer(total) {
    const hours = Math.floor(total / 3600);
    const minutes = Math.floor((total % 3600) / 60);
    const seconds = total % 60;
    const pad = value => String(value).padStart(2, '0');
    return hours > 0 ? `${hours}:${pad(minutes)}:${pad(seconds)}` : `${minutes}:${pad(seconds)}`;
}

function stopTimer() {
    if (timerInterval) {
        clearInterval(timerInterval);
        timerInterval = null;
    }
}

function tickTimer() {
    if (!destroyBtn) return;
    timerSeconds -= 1;
    if (timerSeconds > 0) {
        if (timerLabel) timerLabel.textContent = formatTimer(timerSeconds);
        return;
    }
    timerSeconds = 0;
    destroyBtn.classList.remove('ci-btn-off');
    if (timerLabel) {
        timerLabel.remove();
        timerLabel = null;
    }
    stopTimer();
}

async function requestDestroy() {
    if (timerSeconds > 0 || !destroyBtn) return;
    let message = text('cell.destroy_confirm_message', { x: cellX, y: cellY });
    if (cellData?.build_name) message += '\n' + text('cell.destroy_refund');
    const confirmed = await dialogs.confirm({
        title: text('cell.destroy_confirm_title'),
        message,
        icon: buildTile(cellData),
        tone: 'danger',
        confirmText: text('cell.destroy_confirm_action')
    });
    if (!confirmed) return;
    sendCallbackMessage("grid_destroy", function (err) {
        if (err) {
            showNotification(err.message || text('cell.destroy_failed'), "error");
            return;
        }
        showNotification(text('cell.destroy_success'), 'success');
        close();
        sendMessage("user_get_data");
    }, { x: cellX, y: cellY });
}

function addDestroyButton(acts, cell) {
    timerSeconds = Number(cell.destroy_timer) || 0;
    destroyBtn = element('button', 'ci-btn ci-btn-red' + (timerSeconds > 0 ? ' ci-btn-off' : ''), text('cell.destroy_cell'));
    destroyBtn.type = 'button';
    if (timerSeconds > 0) {
        timerLabel = element('small', undefined, formatTimer(timerSeconds));
        destroyBtn.appendChild(timerLabel);
    }
    destroyBtn.addEventListener('click', requestDestroy);
    acts.appendChild(destroyBtn);
}

function addAction(acts, key, cls, sub) {
    const btn = element('button', 'ci-btn' + (cls ? ' ' + cls : ''), text(key));
    btn.type = 'button';
    if (sub) btn.appendChild(element('small', undefined, sub));
    btn.addEventListener('click', () => {
        console.log(text(key));
        if (key === 'cell.info') showScreen(infoScreen);
    });
    acts.appendChild(btn);
}

function buildActions(cell) {
    const acts = element('div', 'ci-acts');
    acts.appendChild(element('div', 'ci-label', text('cell.actions')));
    if (cell.can_train) addAction(acts, 'cell.train_troops', 'ci-btn-main');
    if (cell.can_build) addAction(acts, 'cell.build', '');
    if (cell.can_recruit) addAction(acts, 'cell.recruit', '');
    if (cell.build_name && cell.build_level_max && cell.build_level < cell.build_level_max) addAction(acts, 'cell.upgrade', '');
    addAction(acts, 'cell.info', 'ci-btn-accent');
    if (cell.can_split) addAction(acts, 'cell.split', 'ci-btn-wide');
    if (cell.build_name) addAction(acts, 'cell.destroy_building', 'ci-btn-red');
    if (cell.own) addDestroyButton(acts, cell);
    return acts;
}

function buildHeader(title, subtitle, withBack) {
    const header = element('div', 'ci-header');
    if (withBack) {
        const back = element('button', 'ci-icon-btn', '‹');
        back.type = 'button';
        back.setAttribute('aria-label', text('cell.back'));
        back.addEventListener('click', () => showScreen(mainScreen));
        header.appendChild(back);
    }
    const titleBlock = element('div', 'ci-header-title');
    titleBlock.appendChild(element('div', 'ci-title', title));
    if (subtitle) titleBlock.appendChild(element('div', 'ci-subtitle', subtitle));
    header.appendChild(titleBlock);
    const closeButton = element('button', 'ci-icon-btn', '×');
    closeButton.type = 'button';
    closeButton.setAttribute('aria-label', text('cell.close'));
    closeButton.addEventListener('click', close);
    header.appendChild(closeButton);
    return header;
}

function buildMainScreen(cell) {
    const screen = element('div', 'ci-screen');
    const header = buildHeader(text('cell.title', { x: cellX, y: cellY }), cell.country ? String(cell.country) : undefined, false);
    focusTarget = header.querySelector('.ci-icon-btn');
    screen.appendChild(header);
    const body = element('div', 'ci-body');
    body.appendChild(buildTile(cell));
    body.appendChild(buildResources(cell));
    body.appendChild(buildActions(cell));
    screen.appendChild(body);
    return screen;
}

function buildInfoScreen(cell) {
    const screen = element('div', 'ci-screen');
    screen.hidden = true;
    screen.appendChild(buildHeader(text('cell.info'), text('cell.title', { x: cellX, y: cellY }), true));
    screen.appendChild(element('div', 'ci-info-empty'));
    return screen;
}

function buildGrab() {
    const grab = element('button', 'ci-grab');
    grab.type = 'button';
    grab.setAttribute('aria-label', text('cell.collapse'));
    grab.addEventListener('click', collapse);
    return grab;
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

function open(x, y, cell) {
    if (overlay || !document.body) return;
    const data = cell && typeof cell === 'object' ? cell : {};
    previousFocus = document.activeElement;
    closing = false;
    collapsed = false;
    cellData = data;
    cellX = Number.isFinite(x) ? Math.trunc(x) : 0;
    cellY = Number.isFinite(y) ? Math.trunc(y) : 0;
    stopTimer();
    destroyBtn = null;
    timerLabel = null;
    timerSeconds = 0;

    overlay = element('div', 'ci-overlay ci-entering');
    panel = element('div', 'ci-panel');
    panel.appendChild(buildGrab());
    mainScreen = buildMainScreen(data);
    panel.appendChild(mainScreen);
    infoScreen = buildInfoScreen(data);
    panel.appendChild(infoScreen);
    overlay.appendChild(panel);

    if (timerSeconds > 0) timerInterval = setInterval(tickTimer, 1000);

    overlay.addEventListener('pointerdown', handlePointerDown);
    overlay.addEventListener('keydown', handleKeydown);
    document.body.appendChild(overlay);
    document.documentElement.classList.add('ci-open');
    requestAnimationFrame(() => {
        overlay.classList.remove('ci-entering');
        if (focusTarget) focusTarget.focus({ preventScroll: true });
    });
}

export const cellInfo = {
    open,
    close,
    isOpen: () => overlay !== null
};