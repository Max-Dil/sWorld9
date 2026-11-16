// client/js/game/cell_info.js
import { dialogs } from '/js/game/dialogs.js';
import { showNotification } from '/js/game/notifications.js';
import { sendCallbackMessage, sendMessage } from '/js/game/websockets.js';
import { getPrice, getStateValue } from '/js/game/prices.js';
import { buildCellGuide } from '/js/game/cell_guide.js';

const EXIT_DURATION = 180;
const NEUTRAL_COLOR = '#555';
const FOCUSABLE = 'button:not([disabled])';
const SVG_NS = 'http://www.w3.org/2000/svg';
const RESOURCE_ORDER = ['money', 'wood', 'stone', 'iron', 'gold'];
const SPLIT_SLOT_DIRS = { up: [0, -1], down: [0, 1], left: [-1, 0], right: [1, 0] };

const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');

let overlay = null;
let panel = null;
let mainScreen = null;
let infoScreen = null;
let buildScreen = null;
let buildList = null;
let recruitScreen = null;
let recruitList = null;
let splitScreen = null;
let splitAmountInput = null;
let splitDistLine = null;
let splitNote = null;
let splitConfirm = null;
let upgradeScreen = null;
let demolishScreen = null;
let upgradePriceBox = null;
let upgradeNote = null;
let upgradeConfirm = null;
let demolishRefundBox = null;
let demolishNote = null;
let demolishConfirm = null;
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
let recruitBtn = null;
let recruitTimerLabel = null;
let splitBtn = null;
let splitTimerLabel = null;
let busyTimerSeconds = 0;
let upgradeBtn = null;
let upgradeTimerLabel = null;
let demolishBtn = null;
let demolishTimerLabel = null;
let buildTimerSeconds = 0;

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

function addEnergyCost(btn, amount) {
    const badge = element('span', 'ci-energy');
    badge.appendChild(document.createTextNode(String(amount)));
    const icon = document.createElement('img');
    icon.src = 'res/images/other/lightning.png';
    icon.alt = '';
    icon.draggable = false;
    badge.appendChild(icon);
    btn.appendChild(badge);
    return badge;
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
    const screens = [mainScreen, infoScreen, buildScreen, recruitScreen, splitScreen, upgradeScreen, demolishScreen];
    for (let i = 0; i < screens.length; i++) {
        const item = screens[i];
        if (item) item.hidden = item !== screen;
    }
}

function resetBuildMenus() {
    buildScreen = null;
    buildList = null;
    recruitScreen = null;
    recruitList = null;
    splitScreen = null;
    splitAmountInput = null;
    splitDistLine = null;
    splitNote = null;
    splitConfirm = null;
    upgradeScreen = null;
    demolishScreen = null;
    upgradePriceBox = null;
    upgradeNote = null;
    upgradeConfirm = null;
    demolishRefundBox = null;
    demolishNote = null;
    demolishConfirm = null;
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
        recruitBtn = null;
        recruitTimerLabel = null;
        splitBtn = null;
        splitTimerLabel = null;
        busyTimerSeconds = 0;
        upgradeBtn = null;
        upgradeTimerLabel = null;
        demolishBtn = null;
        demolishTimerLabel = null;
        buildTimerSeconds = 0;
        resetBuildMenus();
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

function updateRecruitLock() {
    if (!recruitBtn) return;
    const remain = busyTimerSeconds > buildTimerSeconds ? busyTimerSeconds : buildTimerSeconds;
    if (remain > 0) {
        recruitBtn.classList.add('ci-btn-off');
        if (recruitTimerLabel) {
            recruitTimerLabel.textContent = formatTimer(remain);
        } else {
            recruitTimerLabel = element('small', undefined, formatTimer(remain));
            recruitBtn.appendChild(recruitTimerLabel);
        }
        return;
    }
    recruitBtn.classList.remove('ci-btn-off');
    if (recruitTimerLabel) {
        recruitTimerLabel.remove();
        recruitTimerLabel = null;
    }
}

function tickTimer() {
    if (timerSeconds > 0) {
        timerSeconds -= 1;
        if (timerSeconds > 0) {
            if (timerLabel) timerLabel.textContent = formatTimer(timerSeconds);
        } else {
            destroyBtn.classList.remove('ci-btn-off');
            if (timerLabel) {
                timerLabel.remove();
                timerLabel = null;
            }
        }
    }
    if (busyTimerSeconds > 0) {
        busyTimerSeconds -= 1;
        if (busyTimerSeconds > 0) {
            if (splitTimerLabel) splitTimerLabel.textContent = formatTimer(busyTimerSeconds);
        } else {
            if (splitBtn) splitBtn.classList.remove('ci-btn-off');
            if (splitTimerLabel) {
                splitTimerLabel.remove();
                splitTimerLabel = null;
            }
        }
    }
    if (buildTimerSeconds > 0) {
        buildTimerSeconds -= 1;
        if (buildTimerSeconds > 0) {
            if (upgradeTimerLabel) upgradeTimerLabel.textContent = formatTimer(buildTimerSeconds);
            if (demolishTimerLabel) demolishTimerLabel.textContent = formatTimer(buildTimerSeconds);
        } else {
            if (upgradeBtn) upgradeBtn.classList.remove('ci-btn-off');
            if (upgradeTimerLabel) {
                upgradeTimerLabel.remove();
                upgradeTimerLabel = null;
            }
            if (demolishBtn) demolishBtn.classList.remove('ci-btn-off');
            if (demolishTimerLabel) {
                demolishTimerLabel.remove();
                demolishTimerLabel = null;
            }
        }
    }
    updateRecruitLock();
    if (timerSeconds <= 0 && busyTimerSeconds <= 0 && buildTimerSeconds <= 0) stopTimer();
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
        confirmText: text('cell.destroy_confirm_action'),
        cost: 1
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
        if (key === 'cell.info') showScreen(infoScreen);
    });
    acts.appendChild(btn);
}

function addBuildButton(acts) {
    const btn = element('button', 'ci-btn', text('cell.build'));
    btn.type = 'button';
    btn.addEventListener('click', openBuildScreen);
    acts.appendChild(btn);
}

function addRecruitButton(acts, cell) {
    busyTimerSeconds = Number(cell.unit_timer) || 0;
    const remain = busyTimerSeconds > buildTimerSeconds ? busyTimerSeconds : buildTimerSeconds;
    recruitBtn = element('button', 'ci-btn' + (remain > 0 ? ' ci-btn-off' : ''), text('cell.recruit'));
    recruitBtn.type = 'button';
    if (remain > 0) {
        recruitTimerLabel = element('small', undefined, formatTimer(remain));
        recruitBtn.appendChild(recruitTimerLabel);
    }
    recruitBtn.addEventListener('click', openRecruitScreen);
    acts.appendChild(recruitBtn);
}

function addSplitButton(acts, cell) {
    busyTimerSeconds = Number(cell.unit_timer) || 0;
    splitBtn = element('button', 'ci-btn ci-btn-wide' + (busyTimerSeconds > 0 ? ' ci-btn-off' : ''), text('cell.split'));
    splitBtn.type = 'button';
    if (busyTimerSeconds > 0) {
        splitTimerLabel = element('small', undefined, formatTimer(busyTimerSeconds));
        splitBtn.appendChild(splitTimerLabel);
    }
    splitBtn.addEventListener('click', openSplitScreen);
    acts.appendChild(splitBtn);
}

function addUpgradeButton(acts) {
    const btn = element('button', 'ci-btn' + (buildTimerSeconds > 0 ? ' ci-btn-off' : ''), text('cell.upgrade'));
    btn.type = 'button';
    if (buildTimerSeconds > 0) {
        upgradeTimerLabel = element('small', undefined, formatTimer(buildTimerSeconds));
        btn.appendChild(upgradeTimerLabel);
    }
    btn.addEventListener('click', openUpgradeScreen);
    upgradeBtn = btn;
    acts.appendChild(btn);
}

function addDemolishButton(acts) {
    const btn = element('button', 'ci-btn ci-btn-red' + (buildTimerSeconds > 0 ? ' ci-btn-off' : ''), text('cell.destroy_building'));
    btn.type = 'button';
    if (buildTimerSeconds > 0) {
        demolishTimerLabel = element('small', undefined, formatTimer(buildTimerSeconds));
        btn.appendChild(demolishTimerLabel);
    }
    btn.addEventListener('click', openDemolishScreen);
    demolishBtn = btn;
    acts.appendChild(btn);
}

function buildActions(cell) {
    const acts = element('div', 'ci-acts');
    acts.appendChild(element('div', 'ci-label', text('cell.actions')));
    buildTimerSeconds = Number(cell.build_timer) || 0;
    if (cell.can_build) addBuildButton(acts);
    if (cell.can_recruit) addRecruitButton(acts, cell);
    if (cell.own && cell.build_name && cell.build_level_max && cell.build_level < cell.build_level_max) {
        addUpgradeButton(acts);
    }
    addAction(acts, 'cell.info', 'ci-btn-accent');
    if (cell.can_split) addSplitButton(acts, cell);
    if (cell.own && cell.build_name && cell.build_name !== 'capital') addDemolishButton(acts);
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
    screen.appendChild(buildCellGuide(cell));
    return screen;
}

function resourceLabel(name) {
    return text('cell.' + name);
}

function buildName(cell) {
    return text('cell.build_' + cell.build_name);
}

function buildNextTile(cell) {
    const tile = element('div', 'ci-tile');
    if (cell.build_next_image) {
        const img = document.createElement('img');
        img.src = cell.build_next_image.src;
        img.alt = '';
        img.draggable = false;
        tile.appendChild(img);
    } else {
        const fill = element('div', 'ci-cell-fill');
        fill.style.background = cell.color || NEUTRAL_COLOR;
        tile.appendChild(fill);
    }
    return tile;
}

function buildPriceRows(box, price, have) {
    box.textContent = '';
    let lack = false;
    for (let i = 0; i < RESOURCE_ORDER.length; i++) {
        const name = RESOURCE_ORDER[i];
        const need = price[name];
        if (!need || need <= 0) continue;
        const owned = Math.floor(have[name] ?? 0);
        const row = element('div', 'ci-row');
        row.appendChild(element('span', 'ci-row-label', resourceLabel(name)));
        const value = element('span', 'ci-row-value', owned + '/' + need);
        if (owned < need) {
            value.classList.add('ci-lack');
            lack = true;
        }
        row.appendChild(value);
        box.appendChild(row);
    }
    return lack;
}

function buildRefundRows(box, refund) {
    box.textContent = '';
    let any = false;
    for (let i = 0; i < RESOURCE_ORDER.length; i++) {
        const name = RESOURCE_ORDER[i];
        const amount = refund[name];
        if (!amount || amount <= 0) continue;
        const row = element('div', 'ci-row');
        row.appendChild(element('span', 'ci-row-label', resourceLabel(name)));
        row.appendChild(element('span', 'ci-row-value ci-refund', '+' + amount));
        box.appendChild(row);
        any = true;
    }
    if (!any) box.appendChild(element('div', 'ci-note', text('cell.demolish_refund_empty')));
}

function showUpgradePriceError() {
    if (upgradeNote) {
        upgradeNote.textContent = text('cell.price_error');
        upgradeNote.hidden = false;
        upgradeNote.classList.add('ci-note-err');
    }
    if (upgradeConfirm) upgradeConfirm.disabled = true;
}

function showDemolishPriceError() {
    if (demolishNote) {
        demolishNote.textContent = text('cell.price_error');
        demolishNote.hidden = false;
        demolishNote.classList.add('ci-note-err');
    }
    if (demolishConfirm) demolishConfirm.disabled = true;
}

function loadPrice() {
    const cell = cellData;
    const buildType = typeof cell?.build_type === 'number' ? cell.build_type : null;
    if (buildType === null || !cell.states) {
        showUpgradePriceError();
        showDemolishPriceError();
        return;
    }
    const level = cell.build_level || 1;
    const user = cell.user || {};
    const have = {
        money: user.money ?? 0,
        wood: user.wood ?? 0,
        stone: user.stone ?? 0,
        iron: user.iron ?? 0,
        gold: user.gold ?? 0
    };
    if (upgradePriceBox) {
        const price = getPrice(cell.states, user, null, { kind: 'build', build_type: buildType, level: level + 1 });
        if (!price) {
            showUpgradePriceError();
        } else {
            const lack = buildPriceRows(upgradePriceBox, price, have);
            if (lack) {
                upgradeNote.textContent = text('common.not_enough_resources');
                upgradeNote.hidden = false;
                upgradeNote.classList.add('ci-note-err');
            } else {
                upgradeNote.hidden = true;
            }
            upgradeConfirm.disabled = lack;
        }
    }
    if (demolishRefundBox) {
        const refund = getPrice(cell.states, user, null, { kind: 'refund', build_type: buildType, level: level });
        if (!refund) {
            showDemolishPriceError();
        } else {
            buildRefundRows(demolishRefundBox, refund);
            demolishNote.hidden = true;
            demolishConfirm.disabled = false;
        }
    }
}

function requestUpgrade() {
    if (!upgradeConfirm || upgradeConfirm.disabled) return;
    upgradeConfirm.disabled = true;
    sendCallbackMessage("grid_build_upgrade", function (err) {
        if (!overlay) return;
        if (err) {
            showNotification(err.message || text('cell.upgrade_failed'), "error");
            upgradeConfirm.disabled = false;
            return;
        }
        showNotification(text('cell.upgrade_success'), 'success');
        close();
        sendMessage("user_get_data");
    }, { x: cellX, y: cellY });
}

async function requestDemolish() {
    if (!demolishConfirm || demolishConfirm.disabled) return;
    const confirmed = await dialogs.confirm({
        title: text('cell.demolish_confirm_title'),
        message: text('cell.demolish_confirm_message', { x: cellX, y: cellY }),
        icon: buildTile(cellData),
        tone: 'danger',
        confirmText: text('cell.demolish_confirm_action')
    });
    if (!confirmed || !overlay) return;
    demolishConfirm.disabled = true;
    sendCallbackMessage("grid_build_destroy", function (err) {
        if (!overlay) return;
        if (err) {
            showNotification(err.message || text('cell.demolish_failed'), "error");
            demolishConfirm.disabled = false;
            return;
        }
        showNotification(text('cell.demolish_success'), 'success');
        close();
        sendMessage("user_get_data");
    }, { x: cellX, y: cellY });
}

function buildUpgradeScreen() {
    const cell = cellData;
    const level = cell.build_level || 1;
    const screen = element('div', 'ci-screen');
    screen.hidden = true;
    screen.appendChild(buildHeader(text('cell.upgrade_title'), buildName(cell) + ' · ' + text('cell.level_to', { from: level, to: level + 1 }), true));
    const body = element('div', 'ci-body');
    body.appendChild(buildNextTile(cell));
    const info = element('div', 'ci-build-info');
    info.appendChild(element('div', 'ci-build-name', buildName(cell)));
    const levelLine = element('div', 'ci-level-line');
    levelLine.appendChild(element('span', 'ci-level-from', String(level)));
    levelLine.appendChild(element('span', 'ci-level-arrow', '→'));
    levelLine.appendChild(element('span', 'ci-level-to', String(level + 1)));
    info.appendChild(levelLine);
    body.appendChild(info);
    const cost = element('div', 'ci-cost');
    cost.appendChild(element('div', 'ci-label', text('cell.upgrade_cost')));
    upgradeNote = element('div', 'ci-note', text('cell.price_loading'));
    cost.appendChild(upgradeNote);
    upgradePriceBox = element('div', 'ci-price');
    cost.appendChild(upgradePriceBox);
    body.appendChild(cost);
    const acts = element('div', 'ci-acts');
    upgradeConfirm = element('button', 'ci-btn ci-btn-wide ci-btn-main', text('cell.upgrade_action'));
    upgradeConfirm.type = 'button';
    addEnergyCost(upgradeConfirm, 1);
    upgradeConfirm.disabled = true;
    upgradeConfirm.addEventListener('click', requestUpgrade);
    acts.appendChild(upgradeConfirm);
    body.appendChild(acts);
    screen.appendChild(body);
    return screen;
}

function buildDemolishScreen() {
    const cell = cellData;
    const level = cell.build_level || 1;
    const screen = element('div', 'ci-screen');
    screen.hidden = true;
    const subtitle = cell.build_level_max
        ? buildName(cell) + ' · ' + text('cell.building_level', { level: level, max: cell.build_level_max })
        : buildName(cell);
    screen.appendChild(buildHeader(text('cell.demolish_title'), subtitle, true));
    const body = element('div', 'ci-body');
    body.appendChild(buildTile(cell));
    const info = element('div', 'ci-build-info');
    info.appendChild(element('div', 'ci-build-name', buildName(cell)));
    info.appendChild(element('div', 'ci-note ci-note-err', text('cell.demolish_warning')));
    body.appendChild(info);
    const refund = element('div', 'ci-cost');
    refund.appendChild(element('div', 'ci-label', text('cell.demolish_refund')));
    demolishNote = element('div', 'ci-note', text('cell.price_loading'));
    refund.appendChild(demolishNote);
    demolishRefundBox = element('div', 'ci-price');
    refund.appendChild(demolishRefundBox);
    body.appendChild(refund);
    const acts = element('div', 'ci-acts');
    demolishConfirm = element('button', 'ci-btn ci-btn-wide ci-btn-red', text('cell.demolish_action'));
    demolishConfirm.type = 'button';
    addEnergyCost(demolishConfirm, 1);
    demolishConfirm.disabled = true;
    demolishConfirm.addEventListener('click', requestDemolish);
    acts.appendChild(demolishConfirm);
    body.appendChild(acts);
    screen.appendChild(body);
    return screen;
}

function openUpgradeScreen() {
    if (!overlay || !cellData || !cellData.build_name || buildTimerSeconds > 0) return;
    if (!upgradeScreen) {
        upgradeScreen = buildUpgradeScreen();
        panel.appendChild(upgradeScreen);
        loadPrice();
    }
    showScreen(upgradeScreen);
}

function openDemolishScreen() {
    if (!overlay || !cellData || !cellData.build_name || buildTimerSeconds > 0) return;
    if (!demolishScreen) {
        demolishScreen = buildDemolishScreen();
        panel.appendChild(demolishScreen);
        loadPrice();
    }
    showScreen(demolishScreen);
}

function requestBuild(buildType, btn) {
    if (!overlay || btn.disabled) return;
    btn.disabled = true;
    sendCallbackMessage("grid_build_buy", function (err) {
        if (!overlay) return;
        if (err) {
            showNotification(err.message || text('cell.build_failed'), "error");
            btn.disabled = false;
            return;
        }
        showNotification(text('cell.build_success'), 'success');
        close();
        sendMessage("user_get_data");
    }, { x: cellX, y: cellY, build_type: buildType });
}

function buildTypeIdList(idTypes) {
    const ids = idTypes instanceof Map ? Array.from(idTypes.keys()) : Object.keys(idTypes);
    const list = [];
    for (let i = 0; i < ids.length; i++) {
        const id = Number(ids[i]);
        if (Number.isInteger(id) && id > 0) list.push(id);
    }
    list.sort((a, b) => a - b);
    return list;
}

function buildPriceLine(price, have) {
    const line = element('div', 'ci-build-price');
    for (let i = 0; i < RESOURCE_ORDER.length; i++) {
        const res = RESOURCE_ORDER[i];
        const need = price[res];
        if (!need || need <= 0) continue;
        const span = element('span', undefined, resourceLabel(res) + ' ' + Math.floor(have[res] ?? 0) + '/' + need);
        if ((have[res] ?? 0) < need) span.classList.add('ci-lack');
        line.appendChild(span);
    }
    return line;
}

function renderBuildList() {
    const cell = cellData;
    buildList.textContent = '';
    const states = cell.states;
    const user = cell.user || {};
    const images = cell.images || {};
    const idTypes = states?.build?.id_type;
    if (!idTypes) {
        buildList.appendChild(element('div', 'ci-note ci-note-err', text('cell.price_error')));
        return;
    }
    const have = {
        money: user.money ?? 0,
        wood: user.wood ?? 0,
        stone: user.stone ?? 0,
        iron: user.iron ?? 0,
        gold: user.gold ?? 0
    };
    const ids = buildTypeIdList(idTypes);
    for (let i = 0; i < ids.length; i++) {
        const buildType = ids[i];
        const name = getStateValue(idTypes, buildType);
        if (!name) continue;
        const price = getPrice(states, user, null, { kind: 'build', build_type: buildType, level: 1 });
        const item = element('div', 'ci-build-item');
        const tile = element('div', 'ci-build-icon');
        const img = images[name + '1'];
        if (img) {
            const el = document.createElement('img');
            el.src = img.src;
            el.alt = '';
            el.draggable = false;
            tile.appendChild(el);
        } else {
            tile.appendChild(element('div', 'ci-build-noimg', '?'));
        }
        item.appendChild(tile);
        const info = element('div', 'ci-build-info');
        info.appendChild(element('div', 'ci-build-name', text('cell.build_' + name)));
        if (price) {
            info.appendChild(buildPriceLine(price, have));
        } else {
            info.appendChild(element('div', 'ci-note ci-note-err', text('cell.price_error')));
        }
        item.appendChild(info);
        const btn = element('button', 'ci-btn ci-build-btn', text('cell.build_action'));
        btn.type = 'button';
        addEnergyCost(btn, 1);
        if (!price) {
            btn.disabled = true;
        } else {
            let lack = false;
            for (let j = 0; j < RESOURCE_ORDER.length; j++) {
                const need = price[RESOURCE_ORDER[j]];
                if (need && (have[RESOURCE_ORDER[j]] ?? 0) < need) {
                    lack = true;
                    break;
                }
            }
            if (lack) {
                btn.disabled = true;
                btn.appendChild(element('small', undefined, text('cell.build_lack')));
            } else {
                btn.addEventListener('click', () => requestBuild(buildType, btn));
            }
        }
        item.appendChild(btn);
        buildList.appendChild(item);
    }
}

function buildBuildScreen() {
    const screen = element('div', 'ci-screen');
    screen.hidden = true;
    screen.appendChild(buildHeader(text('cell.build'), text('cell.title', { x: cellX, y: cellY }), true));
    buildList = element('div', 'ci-build-list');
    screen.appendChild(buildList);
    renderBuildList();
    return screen;
}

function openBuildScreen() {
    if (!overlay || !cellData || !cellData.states) return;
    if (!buildScreen) {
        buildScreen = buildBuildScreen();
        panel.appendChild(buildScreen);
    }
    showScreen(buildScreen);
}

function unitTypeIdList(unitTypes) {
    const ids = unitTypes instanceof Map ? Array.from(unitTypes.keys()) : Object.keys(unitTypes);
    const list = [];
    for (let i = 0; i < ids.length; i++) {
        const id = Number(ids[i]);
        if (Number.isInteger(id) && id >= 0) list.push(id);
    }
    list.sort((a, b) => a - b);
    return list;
}

function haveResources(user) {
    return {
        money: user.money ?? 0,
        wood: user.wood ?? 0,
        stone: user.stone ?? 0,
        iron: user.iron ?? 0,
        gold: user.gold ?? 0
    };
}

function updateRecruitItem(item) {
    const cell = cellData;
    const user = cell.user || {};
    const raw = Number(item.input.value);
    const valid = Number.isFinite(raw) && raw >= 1;
    const count = valid ? Math.min(Math.trunc(raw), item.maxBatch) : 1;
    if (valid && String(count) !== item.input.value) item.input.value = String(count);
    const price = getPrice(cell.states, user, null, { kind: 'unit', unit_type: item.unitType, count });
    item.priceLine.textContent = '';
    let lack = false;
    if (price) {
        const have = haveResources(user);
        for (let i = 0; i < RESOURCE_ORDER.length; i++) {
            const res = RESOURCE_ORDER[i];
            const need = price[res];
            if (!need || need <= 0) continue;
            const span = element('span', undefined, resourceLabel(res) + ' ' + Math.floor(have[res] ?? 0) + '/' + need);
            if ((have[res] ?? 0) < need) {
                span.classList.add('ci-lack');
                lack = true;
            }
            item.priceLine.appendChild(span);
        }
    }
    const limit = getStateValue(cell.states?.unit?.limit, item.unitType) ?? 0;
    const needSpace = count * limit;
    const occupied = user.military ?? 0;
    const capacity = user.limit_military ?? 0;
    const noSpace = occupied + needSpace > capacity;
    item.spaceLine.textContent = '';
    const spaceSpan = element('span', undefined, text('cell.military_space') + ' ' + occupied + '/' + capacity + ' +' + needSpace);
    if (noSpace) spaceSpan.classList.add('ci-lack');
    item.spaceLine.appendChild(spaceSpan);
    item.btn.textContent = text('cell.recruit_action');
    addEnergyCost(item.btn, 1);
    if (!valid) {
        item.btn.disabled = true;
        return;
    }
    if (noSpace) {
        item.btn.disabled = true;
        item.btn.appendChild(element('small', undefined, text('cell.recruit_no_space')));
        return;
    }
    if (!price || lack) {
        item.btn.disabled = true;
        item.btn.appendChild(element('small', undefined, text('cell.build_lack')));
        return;
    }
    item.btn.disabled = false;
}

function requestRecruit(unitType, count, btn) {
    if (!overlay || btn.disabled) return;
    btn.disabled = true;
    sendCallbackMessage("grid_unit_buy", function (err) {
        if (!overlay) return;
        if (err) {
            showNotification(err.message || text('cell.recruit_failed'), "error");
            btn.disabled = false;
            return;
        }
        showNotification(text('cell.recruit_success'), 'success');
        close();
        sendMessage("user_get_data");
    }, { x: cellX, y: cellY, army_type: unitType, army_count: count });
}

function buildRecruitItem(production, unitType, level) {
    const cell = cellData;
    const images = cell.images || {};
    const unitName = getStateValue(cell.states?.unit?.id_type, unitType);
    if (!unitName) return null;
    const levels = getStateValue(production, unitType);
    const maxBatch = getStateValue(levels, level);
    if (!maxBatch || maxBatch <= 0) return null;
    const item = element('div', 'ci-build-item');
    const tile = element('div', 'ci-build-icon');
    const img = images[unitName + '.png'];
    if (img) {
        const el = document.createElement('img');
        el.src = img.src;
        el.alt = '';
        el.draggable = false;
        tile.appendChild(el);
    } else {
        tile.appendChild(element('div', 'ci-build-noimg', '?'));
    }
    item.appendChild(tile);
    const info = element('div', 'ci-build-info');
    info.appendChild(element('div', 'ci-build-name', text('cell.unit_' + unitName)));
    info.appendChild(element('div', 'ci-note', text('cell.recruit_max', { max: maxBatch })));
    const priceLine = element('div', 'ci-build-price');
    info.appendChild(priceLine);
    const spaceLine = element('div', 'ci-build-price');
    info.appendChild(spaceLine);
    item.appendChild(info);
    const side = element('div', 'ci-recruit-side');
    const input = element('input', 'ci-count');
    input.type = 'number';
    input.inputMode = 'numeric';
    input.min = '1';
    input.max = String(maxBatch);
    input.value = '1';
    input.setAttribute('aria-label', text('cell.recruit_count'));
    const btn = element('button', 'ci-btn ci-build-btn', text('cell.recruit_action'));
    btn.type = 'button';
    const refs = {
        unitType: unitType,
        maxBatch: maxBatch,
        input: input,
        priceLine: priceLine,
        spaceLine: spaceLine,
        btn: btn
    };
    const update = () => updateRecruitItem(refs);
    input.addEventListener('input', update);
    input.addEventListener('change', () => {
        const raw = Number(input.value);
        if (Number.isFinite(raw) && raw >= 1) input.value = String(Math.min(Math.trunc(raw), maxBatch));
        else input.value = '1';
        update();
    });
    btn.addEventListener('click', () => {
        const raw = Number(input.value);
        const count = Number.isFinite(raw) && raw >= 1 ? Math.min(Math.trunc(raw), maxBatch) : 0;
        if (count > 0 && !btn.disabled) requestRecruit(unitType, count, btn);
    });
    side.appendChild(input);
    side.appendChild(btn);
    item.appendChild(side);
    updateRecruitItem(refs);
    return item;
}

function renderRecruitList() {
    const cell = cellData;
    recruitList.textContent = '';
    const states = cell.states;
    const level = cell.build_level || 1;
    const production = states?.build?.unit ? getStateValue(states.build.unit, cell.build_type) : null;
    if (!production || !states?.unit?.id_type || !states?.unit?.limit) {
        recruitList.appendChild(element('div', 'ci-note ci-note-err', text('cell.price_error')));
        return;
    }
    const ids = unitTypeIdList(production);
    let any = false;
    for (let i = 0; i < ids.length; i++) {
        const item = buildRecruitItem(production, ids[i], level);
        if (!item) continue;
        recruitList.appendChild(item);
        any = true;
    }
    if (!any) {
        recruitList.appendChild(element('div', 'ci-note ci-note-err', text('cell.recruit_empty')));
    }
}

function buildRecruitScreen() {
    const cell = cellData;
    const level = cell.build_level || 1;
    const screen = element('div', 'ci-screen');
    screen.hidden = true;
    const subtitle = cell.build_level_max
        ? buildName(cell) + ' · ' + text('cell.building_level', { level: level, max: cell.build_level_max })
        : buildName(cell);
    screen.appendChild(buildHeader(text('cell.recruit_title'), subtitle, true));
    recruitList = element('div', 'ci-build-list');
    screen.appendChild(recruitList);
    renderRecruitList();
    return screen;
}

function openRecruitScreen() {
    if (!overlay || !cellData || !cellData.states || !cellData.build_name || busyTimerSeconds > 0 || buildTimerSeconds > 0) return;
    if (!recruitScreen) {
        recruitScreen = buildRecruitScreen();
        panel.appendChild(recruitScreen);
    }
    showScreen(recruitScreen);
}

function splitMaxAmount() {
    return Math.ceil(Number(cellData?.army_count) || 0) - 1;
}

function buildSplitMiniCell(slot, info, isTarget) {
    const el = element('div', 'ci-split-cell');
    el.dataset.slot = slot;
    if (info) {
        el.classList.add('ci-split-' + info.status);
        if (info.color) {
            const fill = element('div', 'ci-split-fill');
            fill.style.background = info.color;
            el.appendChild(fill);
        }
    } else {
        el.classList.add('ci-split-none');
    }
    if (isTarget) el.classList.add('ci-split-target');
    return el;
}

function buildSplitArrow(target) {
    const angle = Math.atan2(target.dy, target.dx) * 180 / Math.PI;
    const arrow = svgElement('svg', { viewBox: '0 0 24 24', 'aria-hidden': 'true' });
    arrow.classList.add('ci-split-arrow');
    arrow.style.transform = 'rotate(' + angle + 'deg)';
    arrow.appendChild(svgElement('path', {
        d: 'M4 12h13M12 6l7 6-7 6',
        stroke: '#6fd08c',
        'stroke-width': '2.4',
        fill: 'none',
        'stroke-linecap': 'round',
        'stroke-linejoin': 'round'
    }));
    return arrow;
}

function buildSplitGrid() {
    const cell = cellData;
    const target = cell.split_target;
    const neighbors = cell.split_neighbors || {};
    const wrap = element('div', 'ci-split-grid');
    for (const slot in SPLIT_SLOT_DIRS) {
        const dir = SPLIT_SLOT_DIRS[slot];
        const isTarget = !!target && target.dx === dir[0] && target.dy === dir[1];
        wrap.appendChild(buildSplitMiniCell(slot, neighbors[slot], isTarget));
    }
    const center = element('div', 'ci-split-cell');
    center.dataset.slot = 'center';
    if (cell.unit_image) {
        const img = document.createElement('img');
        img.src = cell.unit_image.src;
        img.alt = '';
        img.draggable = false;
        center.appendChild(img);
    } else {
        const fill = element('div', 'ci-split-fill');
        fill.style.background = cell.color || NEUTRAL_COLOR;
        center.appendChild(fill);
    }
    if (target) center.appendChild(buildSplitArrow(target));
    wrap.appendChild(center);
    return wrap;
}

function updateSplitScreen() {
    const cell = cellData;
    const maxAmount = splitMaxAmount();
    const raw = Number(splitAmountInput.value);
    const valid = Number.isFinite(raw) && Number.isInteger(raw) && raw >= 1 && raw <= maxAmount;
    if (valid && String(raw) !== splitAmountInput.value) splitAmountInput.value = String(raw);
    const target = cell.split_target;
    splitDistLine.hidden = !valid;
    splitNote.classList.remove('ci-note-err');
    if (!target) {
        splitNote.textContent = text('unit.split_no_free_cells');
        splitNote.classList.add('ci-note-err');
        splitNote.hidden = false;
        splitConfirm.disabled = true;
        return;
    }
    if (maxAmount < 1) {
        splitNote.textContent = text('cell.split_min');
        splitNote.classList.add('ci-note-err');
        splitNote.hidden = false;
        splitConfirm.disabled = true;
        return;
    }
    if (valid) {
        const remain = Math.round((Number(cell.army_count) - raw) * 100) / 100;
        splitDistLine.textContent = text('cell.split_stay') + ' ' + remain + ' · ' + text('cell.split_move') + ' ' + raw;
        splitNote.textContent = text('cell.split_dest', { x: cellX + target.dx, y: cellY + target.dy });
        splitNote.hidden = false;
        splitConfirm.disabled = false;
        return;
    }
    splitNote.textContent = text('unit.split_invalid', { max: maxAmount });
    splitNote.classList.add('ci-note-err');
    splitNote.hidden = false;
    splitConfirm.disabled = true;
}

function requestSplit() {
    if (!splitConfirm || splitConfirm.disabled) return;
    const amount = Number(splitAmountInput.value);
    splitConfirm.disabled = true;
    sendCallbackMessage("grid_unit_split", function (err) {
        if (!overlay) return;
        if (err) {
            showNotification(err.message || text('unit.split_failed'), "error");
            splitConfirm.disabled = false;
            return;
        }
        showNotification(text('unit.split_success'), 'success');
        close();
        sendMessage("user_get_data");
    }, { x: cellX, y: cellY, amount: amount });
}

function buildSplitScreen() {
    const cell = cellData;
    const screen = element('div', 'ci-screen');
    screen.hidden = true;
    const subtitle = cell.unit_name ? text('cell.unit_' + cell.unit_name) : undefined;
    screen.appendChild(buildHeader(text('unit.split_title'), subtitle, true));
    const body = element('div', 'ci-body');
    const section = element('div', 'ci-split-wrap');
    section.appendChild(buildSplitGrid());
    const row = element('div', 'ci-split-row');
    row.appendChild(element('span', 'ci-row-label', text('cell.split_amount')));
    splitAmountInput = element('input', 'ci-count ci-split-input');
    splitAmountInput.type = 'number';
    splitAmountInput.inputMode = 'numeric';
    splitAmountInput.min = '1';
    splitAmountInput.max = String(Math.max(splitMaxAmount(), 1));
    splitAmountInput.value = '1';
    splitAmountInput.setAttribute('aria-label', text('cell.split_amount'));
    row.appendChild(splitAmountInput);
    section.appendChild(row);
    splitDistLine = element('div', 'ci-split-dist');
    section.appendChild(splitDistLine);
    splitNote = element('div', 'ci-note');
    section.appendChild(splitNote);
    body.appendChild(section);
    const acts = element('div', 'ci-acts');
    splitConfirm = element('button', 'ci-btn ci-btn-wide ci-btn-main', text('unit.split_confirm'));
    splitConfirm.type = 'button';
    addEnergyCost(splitConfirm, 1);
    splitConfirm.disabled = true;
    splitConfirm.addEventListener('click', requestSplit);
    acts.appendChild(splitConfirm);
    body.appendChild(acts);
    screen.appendChild(body);
    splitAmountInput.addEventListener('input', updateSplitScreen);
    splitAmountInput.addEventListener('change', updateSplitScreen);
    updateSplitScreen();
    return screen;
}

function openSplitScreen() {
    if (!overlay || !cellData || !cellData.states || !cellData.can_split || busyTimerSeconds > 0) return;
    if (!splitScreen) {
        splitScreen = buildSplitScreen();
        panel.appendChild(splitScreen);
    }
    showScreen(splitScreen);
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
    resetBuildMenus();
    destroyBtn = null;
    timerLabel = null;
    timerSeconds = 0;
    recruitBtn = null;
    recruitTimerLabel = null;
    splitBtn = null;
    splitTimerLabel = null;
    busyTimerSeconds = 0;
    upgradeBtn = null;
    upgradeTimerLabel = null;
    demolishBtn = null;
    demolishTimerLabel = null;
    buildTimerSeconds = 0;

    overlay = element('div', 'ci-overlay ci-entering');
    panel = element('div', 'ci-panel');
    panel.appendChild(buildGrab());
    mainScreen = buildMainScreen(data);
    panel.appendChild(mainScreen);
    infoScreen = buildInfoScreen(data);
    panel.appendChild(infoScreen);
    overlay.appendChild(panel);

    if (timerSeconds > 0 || busyTimerSeconds > 0) timerInterval = setInterval(tickTimer, 1000);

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