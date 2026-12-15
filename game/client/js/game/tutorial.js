// client/js/game/tutorial.js
import { el, t } from '/js/game/panels.js';
import { images } from '/js/game/images.js';
import { sendCallbackMessage } from '/js/game/websockets.js';
import { showNotification } from '/js/game/notifications.js';
import { playSfx, playStinger } from '/js/game/audio.js';

const SVG_NS = 'http://www.w3.org/2000/svg';
const STAGE_NONE = 0;
const STAGE_TOUR = 1;
const STAGE_PRACTICE = 2;
const STAGE_FINISH = 3;
const STAGE_DONE = 4;
let HINTS_KEY = 'tutHints';
let TASK_KEY = 'tutTask';
let BEST_KEY = 'tutTaskBest';
const DESKTOP_WIDTH = 1025;
const SPOT_PAD = 8;
const CARD_GAP = 14;

const TOUR_STEPS = [
    {
        key: 'stats',
        anchor: 'right',
        target: () => document.querySelector('.stats')
    },
    {
        key: 'energy',
        anchor: 'right',
        target: () => document.getElementById('stat-energy-row')
    },
    {
        key: 'politics',
        anchor: 'bottom',
        open: 'dropdown-politics',
        target: () => document.querySelector('#dropdown-politics .dropdown-toggle')
    },
    {
        key: 'more',
        anchor: 'bottom',
        open: 'dropdown-more',
        target: () => document.querySelector('#dropdown-more .dropdown-toggle')
    },
    {
        key: 'actions',
        anchor: 'bottom',
        open: 'dropdown-actions',
        target: () => document.querySelector('#dropdown-actions .dropdown-toggle')
    },
    {
        key: 'mail',
        anchor: 'bottom',
        target: () => document.getElementById('btn-info')
    },
    {
        key: 'chat',
        anchor: 'left',
        target: () => document.getElementById('chat')
    },
    {
        key: 'map',
        anchor: 'center',
        target: () => null
    }
];

const TASKS = [
    { key: 'buy', event: 'cell_buy', image: null },
    { key: 'logger', event: 'build', match: 'logger', image: 'logger1' },
    { key: 'quarry', event: 'build', match: 'quarry', image: 'quarry1' },
    { key: 'warehouse', event: 'build', match: 'warehouse', image: 'warehouse1' },
    { key: 'housing', event: 'build', match: 'housing', image: 'housing1' },
    { key: 'metallurgical', event: 'build', match: 'metallurgical', image: 'metallurgical1' },
    { key: 'gold', event: 'build', match: 'gold', image: 'gold1' },
    { key: 'barracks', event: 'build', match: 'barracks', image: 'barracks1' },
    { key: 'recruit', event: 'recruit', image: 'unit.png' },
    { key: 'move', event: 'unit_move', image: null },
    { key: 'split', event: 'split', image: null },
    { key: 'attack', event: 'unit_attack', image: null }
];

const HINTS = {
    build_logger: { image: 'logger1', title: 'tut.hint_logger_title', text: 'tut.hint_logger_text' },
    build_quarry: { image: 'quarry1', title: 'tut.hint_quarry_title', text: 'tut.hint_quarry_text' },
    build_metallurgical: { image: 'metallurgical1', title: 'tut.hint_metallurgical_title', text: 'tut.hint_metallurgical_text' },
    build_gold: { image: 'gold1', title: 'tut.hint_gold_title', text: 'tut.hint_gold_text' },
    build_warehouse: { image: 'warehouse1', title: 'tut.hint_warehouse_title', text: 'tut.hint_warehouse_text' },
    build_bank: { image: 'bank1', title: 'tut.hint_bank_title', text: 'tut.hint_bank_text' },
    build_housing: { image: 'housing1', title: 'tut.hint_housing_title', text: 'tut.hint_housing_text' },
    build_barracks: { image: 'barracks1', title: 'tut.hint_barracks_title', text: 'tut.hint_barracks_text' },
    build_fortress: { image: 'fortress1', title: 'tut.hint_fortress_title', text: 'tut.hint_fortress_text' },
    build_tank: { image: 'tank1', title: 'tut.hint_tank_title', text: 'tut.hint_tank_text' },
    build_gunner: { image: 'gunner1', title: 'tut.hint_gunner_title', text: 'tut.hint_gunner_text' },
    recruit: { image: 'unit.png', title: 'tut.hint_recruit_title', text: 'tut.hint_recruit_text' },
    move: { image: null, title: 'tut.hint_move_title', text: 'tut.hint_move_text' },
    split: { image: null, title: 'tut.hint_split_title', text: 'tut.hint_split_text' },
    attack: { image: null, title: 'tut.hint_attack_title', text: 'tut.hint_attack_text' },
    demolish: { image: null, title: 'tut.hint_demolish_title', text: 'tut.hint_demolish_text' },
    upgrade: { image: 'capital2', title: 'tut.hint_upgrade_title', text: 'tut.hint_upgrade_text' },
    quest: { image: null, title: 'tut.hint_quest_title', text: 'tut.hint_quest_text' },
    ai: { image: null, title: 'tut.hint_ai_title', text: 'tut.hint_ai_text' }
};

const EVENT_HINTS = {
    recruit: 'recruit',
    unit_move: 'move',
    split: 'split',
    unit_attack: 'attack',
    demolish: 'demolish',
    upgrade: 'upgrade',
    quest_done: 'quest',
    mail_open: 'ai'
};

let opts = { getUser: null, openMail: null };
let ready = false;
let stage = STAGE_NONE;
let stepValue = 0;
let hintQueue = [];
let hintCard = null;
let tour = null;
let taskCard = null;
let taskIndex = 0;
let taskBest = 0;
let taskTimer = null;
let sidePanel = null;
let sideList = null;
let fab = null;
let fabLabel = null;
let panelMode = 'auto';
let modalOpen = false;

function clamp(value, min, max) {
    return value < min ? min : value > max ? max : value;
}

function storageGet(key) {
    try {
        return localStorage.getItem(key);
    } catch (err) {
        console.error('[game/client/js/game/tutorial.js] Error:', err);
        return null;
    }
}

function storageSet(key, value) {
    try {
        localStorage.setItem(key, value);
    } catch (err) { }
}

function readHints() {
    const raw = storageGet(HINTS_KEY);
    if (!raw) return [];
    try {
        const list = JSON.parse(raw);
        return Array.isArray(list) ? list : [];
    } catch (err) {
        console.error('[game/client/js/game/tutorial.js] Error:', err);
        return [];
    }
}

function isHintFired(id) {
    return readHints().indexOf(id) !== -1;
}

function markHintFired(id) {
    const list = readHints();
    list.push(id);
    storageSet(HINTS_KEY, JSON.stringify(list));
}

function readTaskIndex() {
    const value = Number(storageGet(TASK_KEY));
    return Number.isInteger(value) && value >= 0 ? value : 0;
}

function saveTaskIndex(value) {
    storageSet(TASK_KEY, String(value));
    if (stage === STAGE_PRACTICE) setStep(value);
}

function readTaskBest() {
    const value = Number(storageGet(BEST_KEY));
    return Number.isInteger(value) && value >= 0 ? value : 0;
}

function saveTaskBest(value) {
    storageSet(BEST_KEY, String(value));
}

function imgNode(key) {
    const img = images[key];
    if (!img) return null;
    const node = document.createElement('img');
    node.src = img.src;
    node.alt = '';
    node.draggable = false;
    return node;
}

function isDesktop() {
    return window.innerWidth >= DESKTOP_WIDTH;
}

function sendProgress(nextStage, nextStep) {
    stage = nextStage;
    stepValue = nextStep;
    sendCallbackMessage('user_tutorial', function (err) {
        if (err) console.warn('tutorial progress save failed:', err.message);
    }, { stage: nextStage, step: nextStep });
}

function setStep(nextStep) {
    if (nextStep === stepValue) return;
    stepValue = nextStep;
    sendCallbackMessage('user_tutorial', function (err) {
        if (err) console.warn('tutorial progress save failed:', err.message);
    }, { stage: stage, step: nextStep });
}

function showWelcome() {
    const overlay = el('div', 'tut-modal');
    const card = el('div', 'tut-modal-card');
    const head = el('div', 'tut-modal-head');
    head.appendChild(el('span', 'tut-kicker', t('tut.welcome_kicker')));
    head.appendChild(el('h2', 'tut-title', t('tut.welcome_title')));
    card.appendChild(head);
    card.appendChild(el('p', 'tut-lead', t('tut.welcome_lead')));
    const feats = el('div', 'tut-feats');
    for (let i = 1; i <= 4; i++) {
        const row = el('div', 'tut-feat');
        row.appendChild(el('span', 'tut-feat-dot'));
        row.appendChild(el('span', 'tut-feat-text', t('tut.welcome_feat' + i)));
        feats.appendChild(row);
    }
    card.appendChild(feats);
    const note = el('div', 'tut-note');
    note.appendChild(el('span', 'tut-note-badge', t('tut.ai_badge')));
    note.appendChild(el('span', 'tut-note-text', t('tut.welcome_ai')));
    card.appendChild(note);
    const acts = el('div', 'tut-acts');
    const startBtn = el('button', 'tut-btn tut-btn-main', t('tut.welcome_start'));
    const skipBtn = el('button', 'tut-btn tut-btn-ghost', t('tut.welcome_skip'));
    acts.appendChild(startBtn);
    acts.appendChild(skipBtn);
    card.appendChild(acts);
    overlay.appendChild(card);
    document.body.appendChild(overlay);
    modalOpen = true;
    updatePanel();
    playSfx('sfx_ui_open');
    startBtn.addEventListener('click', function () {
        overlay.remove();
        modalOpen = false;
        sendProgress(STAGE_TOUR, 0);
        startTour();
    });
    skipBtn.addEventListener('click', function () {
        overlay.remove();
        modalOpen = false;
        sendProgress(STAGE_DONE, 0);
        updatePanel();
    });
}

function closeTourMenu() {
    if (tour && tour.openMenu) {
        tour.openMenu.classList.remove('active');
        tour.openMenu = null;
    }
}

function endTour(complete) {
    if (!tour) return;
    window.removeEventListener('resize', onTourResize);
    closeTourMenu();
    tour.svg.remove();
    tour.card.remove();
    tour = null;
    if (!complete) {
        sendProgress(STAGE_DONE, 0);
        updatePanel();
        return;
    }
    if (stage < STAGE_PRACTICE) sendProgress(STAGE_PRACTICE, taskIndex);
    startPractice();
    if (stage === STAGE_DONE) panelMode = 'open';
    updatePanel();
}

function placeSpotlight(rect) {
    const w = window.innerWidth;
    const h = window.innerHeight;
    tour.svg.setAttribute('width', w);
    tour.svg.setAttribute('height', h);
    let d = 'M0 0H' + w + 'V' + h + 'H0Z';
    if (rect) {
        const x = Math.max(0, rect.left - SPOT_PAD);
        const y = Math.max(0, rect.top - SPOT_PAD);
        const rW = Math.min(w, rect.right + SPOT_PAD) - x;
        const rH = Math.min(h, rect.bottom + SPOT_PAD) - y;
        d += 'M' + x + ' ' + y + 'H' + (x + rW) + 'V' + (y + rH) + 'H' + x + 'Z';
        tour.ring.setAttribute('x', x);
        tour.ring.setAttribute('y', y);
        tour.ring.setAttribute('width', rW);
        tour.ring.setAttribute('height', rH);
        tour.ring.style.display = '';
    } else {
        tour.ring.style.display = 'none';
    }
    tour.dim.setAttribute('d', d);
}

function placeTourCard(rect) {
    const card = tour.card;
    const vw = window.innerWidth;
    const vh = window.innerHeight;
    const narrow = vw < DESKTOP_WIDTH;
    if (!rect || narrow) {
        card.style.transform = 'translateX(-50%)';
        card.style.left = '50%';
        card.style.top = '';
        card.style.bottom = '12px';
        return;
    }
    card.style.transform = 'none';
    card.style.bottom = '';
    const cw = card.offsetWidth;
    const ch = card.offsetHeight;
    let left = null;
    let top = null;
    if (tour.step.anchor === 'right') left = rect.right + CARD_GAP;
    else if (tour.step.anchor === 'left') left = rect.left - CARD_GAP - cw;
    else if (tour.step.anchor === 'bottom') top = rect.bottom + CARD_GAP;
    else if (tour.step.anchor === 'top') top = rect.top - CARD_GAP - ch;
    if (left !== null && (left < SPOT_PAD || left + cw > vw - SPOT_PAD)) {
        left = null;
        top = rect.bottom + CARD_GAP;
    }
    if (top !== null && top + ch > vh - SPOT_PAD) {
        top = rect.top - CARD_GAP - ch;
    }
    if (left === null) left = rect.left + rect.width / 2 - cw / 2;
    left = clamp(left, SPOT_PAD, Math.max(SPOT_PAD, vw - cw - SPOT_PAD));
    card.style.left = left + 'px';
    if (top !== null) {
        card.style.top = clamp(top, SPOT_PAD, Math.max(SPOT_PAD, vh - ch - SPOT_PAD)) + 'px';
    } else {
        card.style.top = '';
        card.style.bottom = '12px';
    }
}

function buildTourCard() {
    const card = el('div', 'tut-card');
    const head = el('div', 'tut-card-head');
    const stepLabel = el('span', 'tut-card-step');
    head.appendChild(stepLabel);
    const closeBtn = el('button', 'tut-card-close', '×');
    closeBtn.type = 'button';
    head.appendChild(closeBtn);
    card.appendChild(head);
    const title = el('h3', 'tut-card-title');
    card.appendChild(title);
    const text = el('p', 'tut-card-text');
    card.appendChild(text);
    const acts = el('div', 'tut-card-acts');
    const nextBtn = el('button', 'tut-btn tut-btn-main', t('tut.tour_next'));
    acts.appendChild(nextBtn);
    card.appendChild(acts);
    tour.card = card;
    tour.stepLabel = stepLabel;
    tour.title = title;
    tour.text = text;
    tour.nextBtn = nextBtn;
    closeBtn.addEventListener('click', function () {
        endTour(false);
    });
    nextBtn.addEventListener('click', function () {
        showTourStep(tour.index + 1);
    });
}

function buildTourOverlay() {
    const svg = document.createElementNS(SVG_NS, 'svg');
    svg.classList.add('tut-spot');
    const dim = document.createElementNS(SVG_NS, 'path');
    dim.classList.add('tut-spot-dim');
    dim.setAttribute('fill-rule', 'evenodd');
    const ring = document.createElementNS(SVG_NS, 'rect');
    ring.classList.add('tut-spot-ring');
    ring.setAttribute('rx', 10);
    ring.setAttribute('ry', 10);
    svg.appendChild(dim);
    svg.appendChild(ring);
    tour.svg = svg;
    tour.dim = dim;
    tour.ring = ring;
}

function stepRect(target) {
    if (!target || !target.isConnected) return null;
    const rect = target.getBoundingClientRect();
    if (rect.width <= 0 || rect.height <= 0) return null;
    return rect;
}

function onTourResize() {
    if (!tour) return;
    showTourStep(tour.index);
}

function showTourStep(index) {
    let i = index;
    let step = null;
    let rect = null;
    while (i < TOUR_STEPS.length) {
        const candidate = TOUR_STEPS[i];
        rect = candidate.anchor === 'center' ? null : stepRect(candidate.target());
        if (candidate.anchor === 'center' || rect) {
            step = candidate;
            break;
        }
        i++;
    }
    if (!step) {
        endTour(true);
        return;
    }
    closeTourMenu();
    tour.index = i;
    tour.step = step;
    if (step.open) {
        const menu = document.getElementById(step.open);
        if (menu) {
            menu.classList.add('active');
            tour.openMenu = menu;
        }
    }
    tour.stepLabel.textContent = t('tut.tour_step', { n: i + 1, total: TOUR_STEPS.length });
    tour.title.textContent = t('tut.tour_' + step.key + '_title');
    tour.text.textContent = t('tut.tour_' + step.key + '_text');
    tour.nextBtn.textContent = i + 1 >= TOUR_STEPS.length ? t('tut.tour_last') : t('tut.tour_next');
    if (stage === STAGE_TOUR) setStep(i);
    placeSpotlight(rect);
    placeTourCard(rect);
    playSfx('sfx_tab');
}

function startTour(startIndex) {
    if (tour) return;
    tour = { index: 0, step: null, openMenu: null };
    buildTourOverlay();
    buildTourCard();
    document.body.appendChild(tour.svg);
    document.body.appendChild(tour.card);
    window.addEventListener('resize', onTourResize);
    updatePanel();
    showTourStep(typeof startIndex === 'number' ? startIndex : 0);
}

function quitTutorial() {
    hideTaskCard();
    sendProgress(STAGE_DONE, 0);
    panelMode = 'closed';
    updatePanel();
}

function openPanel() {
    panelMode = 'open';
    updatePanel();
}

function closePanel() {
    panelMode = 'closed';
    updatePanel();
}

function jumpToTask(index) {
    if (index >= TASKS.length) return;
    saveTaskIndex(index);
    showTaskCard(index);
    if (!isDesktop()) {
        panelMode = 'closed';
        updatePanel();
    }
}

function refreshPanelList() {
    if (!sideList) return;
    sideList.textContent = '';
    for (let i = 0; i < TASKS.length; i++) {
        const task = TASKS[i];
        const row = el('button', 'tut-side-item');
        row.type = 'button';
        if (i < taskBest) row.classList.add('tut-side-done');
        if (i === taskIndex && stage === STAGE_PRACTICE) row.classList.add('tut-side-active');
        row.appendChild(el('span', 'tut-side-num', String(i + 1)));
        row.appendChild(el('span', 'tut-side-name', t('tut.task_' + task.key + '_title')));
        row.appendChild(el('span', 'tut-side-state', i < taskBest ? '✓' : i === taskIndex ? '●' : '○'));
        row.addEventListener('click', function () {
            jumpToTask(i);
        });
        sideList.appendChild(row);
    }
    const active = sideList.querySelector('.tut-side-active');
    if (active) active.scrollIntoView({ block: 'nearest' });
}

function updatePanel() {
    const blocked = tour !== null || modalOpen;
    const show = ready && !blocked
        && (panelMode === 'open' || (panelMode === 'auto' && stage === STAGE_PRACTICE && isDesktop()));
    if (sidePanel) sidePanel.hidden = !show;
    if (fab) fab.hidden = !(ready && !blocked && stage === STAGE_PRACTICE && !show);
    if (fabLabel) fabLabel.textContent = String(Math.min(taskIndex + 1, TASKS.length));
    if (show) refreshPanelList();
}

function buildSidePanel() {
    const panel = el('aside', 'tut-side');
    panel.hidden = true;
    const head = el('div', 'tut-side-head');
    head.appendChild(el('span', 'tut-side-title', t('tut.side_title')));
    const closeBtn = el('button', 'tut-side-close', '×');
    closeBtn.type = 'button';
    closeBtn.setAttribute('aria-label', t('panel.close'));
    closeBtn.addEventListener('click', closePanel);
    head.appendChild(closeBtn);
    panel.appendChild(head);
    sideList = el('div', 'tut-side-list');
    panel.appendChild(sideList);
    const foot = el('div', 'tut-side-foot');
    const tourBtn = el('button', 'tut-btn tut-btn-ghost', t('tut.side_tour'));
    tourBtn.type = 'button';
    tourBtn.addEventListener('click', startTour);
    const quitBtn = el('button', 'tut-btn tut-btn-ghost', t('tut.abort'));
    quitBtn.type = 'button';
    quitBtn.addEventListener('click', quitTutorial);
    foot.appendChild(tourBtn);
    foot.appendChild(quitBtn);
    panel.appendChild(foot);
    sidePanel = panel;
    document.body.appendChild(panel);
}

function buildFab() {
    const btn = el('button', 'tut-fab');
    btn.type = 'button';
    btn.setAttribute('aria-label', t('tut.side_title'));
    btn.setAttribute('title', t('tut.side_title'));
    const label = el('span', 'tut-fab-label');
    btn.appendChild(label);
    btn.addEventListener('click', openPanel);
    fab = btn;
    fabLabel = label;
    btn.hidden = true;
    document.body.appendChild(btn);
}

function hideTaskCard() {
    if (taskTimer) {
        clearTimeout(taskTimer);
        taskTimer = null;
    }
    if (taskCard) {
        taskCard.remove();
        taskCard = null;
    }
}

function showTaskCard(index) {
    hideTaskCard();
    if (index >= TASKS.length) {
        if (stage === STAGE_DONE) {
            updatePanel();
            return;
        }
        finishPractice();
        return;
    }
    taskIndex = index;
    const task = TASKS[index];
    const card = el('div', 'tut-task');
    const head = el('div', 'tut-task-head');
    head.appendChild(el('span', 'tut-task-step', t('tut.task_step', { n: index + 1, total: TASKS.length })));
    const closeBtn = el('button', 'tut-task-close', '×');
    closeBtn.type = 'button';
    closeBtn.setAttribute('aria-label', t('panel.close'));
    head.appendChild(closeBtn);
    card.appendChild(head);
    const body = el('div', 'tut-task-body');
    const info = el('div', 'tut-task-info');
    info.appendChild(el('h4', 'tut-task-title', t('tut.task_' + task.key + '_title')));
    info.appendChild(el('p', 'tut-task-text', t('tut.task_' + task.key + '_text')));
    body.appendChild(info);
    const img = task.image ? imgNode(task.image) : null;
    if (img) {
        const box = el('div', 'tut-task-img');
        box.appendChild(img);
        body.insertBefore(box, info);
    }
    card.appendChild(body);
    const acts = el('div', 'tut-task-acts');
    const askBtn = el('button', 'tut-btn tut-btn-ghost', t('tut.task_ask'));
    const skipBtn = el('button', 'tut-btn tut-btn-ghost', t('tut.task_skip'));
    acts.appendChild(askBtn);
    acts.appendChild(skipBtn);
    card.appendChild(acts);
    card.appendChild(el('div', 'tut-task-note', t('tut.task_note')));
    taskCard = card;
    document.body.appendChild(card);
    closeBtn.addEventListener('click', function () {
        hideTaskCard();
        updatePanel();
    });
    askBtn.addEventListener('click', function () {
        if (opts.openMail) opts.openMail();
    });
    skipBtn.addEventListener('click', function () {
        const next = taskIndex + 1;
        if (next > taskBest) {
            taskBest = next;
            saveTaskBest(taskBest);
        }
        saveTaskIndex(next);
        showTaskCard(next);
    });
    updatePanel();
}

function completeTask() {
    if (!taskCard || taskCard.classList.contains('tut-task-done')) return;
    playSfx('sfx_progress');
    const next = taskIndex + 1;
    if (next > taskBest) {
        taskBest = next;
        saveTaskBest(taskBest);
    }
    saveTaskIndex(next);
    const card = taskCard;
    card.classList.add('tut-task-done');
    const buttons = card.querySelectorAll('button');
    for (let i = 0; i < buttons.length; i++) buttons[i].disabled = true;
    card.appendChild(el('div', 'tut-task-done-label', t('tut.task_done')));
    taskTimer = setTimeout(function () {
        taskTimer = null;
        if (taskCard === card) showTaskCard(next);
    }, 1100);
}

function finishPractice() {
    saveTaskIndex(TASKS.length);
    hideTaskCard();
    sendProgress(STAGE_FINISH, 0);
    showFinish();
}

function startPractice() {
    showTaskCard(stepValue);
    updatePanel();
}

function showFinish() {
    const overlay = el('div', 'tut-modal');
    const card = el('div', 'tut-modal-card');
    const head = el('div', 'tut-modal-head');
    head.appendChild(el('span', 'tut-kicker', t('tut.finish_kicker')));
    head.appendChild(el('h2', 'tut-title', t('tut.finish_title')));
    card.appendChild(head);
    card.appendChild(el('p', 'tut-lead', t('tut.finish_lead')));
    const note = el('div', 'tut-note');
    note.appendChild(el('span', 'tut-note-badge', t('tut.ai_badge')));
    const noteCol = el('span', 'tut-note-col');
    noteCol.appendChild(el('span', 'tut-note-title', t('tut.finish_ai_title')));
    noteCol.appendChild(el('span', 'tut-note-text', t('tut.finish_ai_text')));
    note.appendChild(noteCol);
    card.appendChild(note);
    const acts = el('div', 'tut-acts');
    const mailBtn = el('button', 'tut-btn tut-btn-main', t('tut.finish_mail'));
    const doneBtn = el('button', 'tut-btn tut-btn-ghost', t('tut.finish_done'));
    acts.appendChild(mailBtn);
    acts.appendChild(doneBtn);
    card.appendChild(acts);
    overlay.appendChild(card);
    document.body.appendChild(overlay);
    modalOpen = true;
    panelMode = 'closed';
    updatePanel();
    playStinger('eco_milestone');
    mailBtn.addEventListener('click', function () {
        overlay.remove();
        modalOpen = false;
        sendProgress(STAGE_DONE, 0);
        updatePanel();
        if (opts.openMail) opts.openMail();
    });
    doneBtn.addEventListener('click', function () {
        overlay.remove();
        modalOpen = false;
        sendProgress(STAGE_DONE, 0);
        updatePanel();
    });
}

function showNextHint() {
    const hint = hintQueue.shift();
    if (hintCard) {
        hintCard.remove();
        hintCard = null;
    }
    if (!hint) return;
    const card = el('div', 'tut-hint');
    if (hint.image) {
        const img = imgNode(hint.image);
        if (img) {
            const box = el('div', 'tut-hint-img');
            box.appendChild(img);
            card.appendChild(box);
        }
    }
    const body = el('div', 'tut-hint-body');
    body.appendChild(el('h4', 'tut-hint-title', t(hint.title)));
    body.appendChild(el('p', 'tut-hint-text', t(hint.text)));
    card.appendChild(body);
    const btn = el('button', 'tut-btn tut-btn-main', t('tut.hint_ok'));
    btn.type = 'button';
    card.appendChild(btn);
    hintCard = card;
    document.body.appendChild(card);
    btn.addEventListener('click', function () {
        if (hintCard === card) {
            card.remove();
            hintCard = null;
        }
        showNextHint();
    });
}

function queueHint(id) {
    const source = HINTS[id];
    if (!source || isHintFired(id)) return;
    markHintFired(id);
    hintQueue.push({ id: id, image: source.image, title: source.title, text: source.text });
    if (!hintCard && hintQueue.length === 1) showNextHint();
}

export function tutorialEvent(name, data) {
    if (!ready) return;
    let hintId = null;
    if (name === 'build' && typeof data === 'string') hintId = HINTS['build_' + data] ? 'build_' + data : null;
    else hintId = EVENT_HINTS[name] || null;
    if (hintId) queueHint(hintId);
    if (stage !== STAGE_PRACTICE) return;
    const task = TASKS[taskIndex];
    if (!task || task.event !== name) return;
    if (task.match && data !== task.match) return;
    if (!taskCard) {
        showTaskCard(taskIndex + 1);
        return;
    }
    completeTask();
}

export function openTutorialPanel() {
    if (!ready) return;
    openPanel();
}

export function initTutorial(options) {
    if (ready) return;
    opts = options || opts;
    const user = opts.getUser ? opts.getUser() : null;
    const uid = user && Number.isInteger(user.id) ? String(user.id) : null;
    if (uid) {
        HINTS_KEY = 'tutHints:' + uid;
        TASK_KEY = 'tutTask:' + uid;
        BEST_KEY = 'tutTaskBest:' + uid;
    }
    let saved = Number(opts.getUser ? opts.getUser()?.tutorial : undefined);
    if (!Number.isInteger(saved) || saved < STAGE_NONE || saved > STAGE_DONE) saved = STAGE_NONE;
    let savedStep = Number(opts.getUser ? opts.getUser()?.tutorial_step : undefined);
    if (!Number.isInteger(savedStep) || savedStep < 0) savedStep = 0;
    stage = saved;
    stepValue = savedStep;
    if (stage === STAGE_PRACTICE) {
        if (stepValue > TASKS.length) stepValue = TASKS.length;
        let local = readTaskIndex();
        if (local > TASKS.length) local = TASKS.length;
        if (local > stepValue) setStep(local);
    } else if (stage === STAGE_TOUR) {
        if (stepValue > TOUR_STEPS.length - 1) stepValue = TOUR_STEPS.length - 1;
    } else {
        stepValue = 0;
    }
    taskBest = Math.max(readTaskBest(), readTaskIndex(), stage === STAGE_PRACTICE ? stepValue : 0);
    ready = true;
    buildSidePanel();
    buildFab();
    window.addEventListener('resize', updatePanel);
    if (stage === STAGE_NONE) showWelcome();
    else if (stage === STAGE_TOUR) startTour(stepValue);
    else if (stage === STAGE_PRACTICE) startPractice();
    else if (stage === STAGE_FINISH) showFinish();
    updatePanel();
}