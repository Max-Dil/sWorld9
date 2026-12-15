// client/js/game/quests.js
import { sendAsyncMessage } from '/js/game/websockets.js';
import { showNotification } from '/js/game/notifications.js';
import { createPanel, el, svgEl, t } from '/js/game/panels.js';
import { playStinger } from '/js/game/audio.js';

const PANEL_WIDTH = 420;

let ctrl = null;
let screenMain = null;
let questsEl = null;
let dailiesEl = null;
let dailyTimerEl = null;
let timerId = null;

const formatters = new Map();

function formatter() {
    const locale = window.i18n && window.i18n.lang === 'ru' ? 'ru-RU' : 'en-US';
    let f = formatters.get(locale);
    if (!f) {
        f = new Intl.NumberFormat(locale);
        formatters.set(locale, f);
    }
    return f;
}

function fmt(value) {
    if (typeof value !== 'number') return '0';
    return formatter().format(value);
}

function glyph() {
    return [
        svgEl('path', { d: 'M4 5h16v3H4zM4 12h10v3H4z', fill: 'none', stroke: 'currentColor', 'stroke-width': 1.5 }),
        svgEl('circle', { cx: 17.5, cy: 14.5, r: 3.5, fill: 'none', stroke: 'currentColor', 'stroke-width': 1.5 }),
        svgEl('path', { d: 'M19.5 13.2l-2.6 2.6-1.2-1.2', fill: 'none', stroke: 'currentColor', 'stroke-width': 1.5 })
    ];
}

function errMessage(err, fallback) {
    return String(err && err.message || t(fallback));
}

function questName(key) {
    return t('quests.q_' + key);
}

function specialText(key) {
    const effect = t('quests.special_' + key);
    return effect !== 'quests.special_' + key ? effect : '';
}

function rewardText(rewards) {
    const parts = [];
    if (rewards.energy > 0) parts.push(t('quests.res_energy', { n: fmt(rewards.energy) }));
    if (rewards.wood > 0) parts.push(t('quests.res_wood', { n: fmt(rewards.wood) }));
    if (rewards.stone > 0) parts.push(t('quests.res_stone', { n: fmt(rewards.stone) }));
    if (rewards.iron > 0) parts.push(t('quests.res_iron', { n: fmt(rewards.iron) }));
    if (rewards.gold > 0) parts.push(t('quests.res_gold', { n: fmt(rewards.gold) }));
    if (rewards.special && specialText(rewards.special)) parts.push(specialText(rewards.special));
    return parts.join(' · ');
}

function buildQuestRow(quest, isDaily) {
    const row = el('div', isDaily ? 'quests-row quests-row-daily' : 'quests-row');

    const head = el('div', 'quests-row-head');
    head.appendChild(el('span', 'quests-row-name', questName(quest.quest_key)));
    head.appendChild(el('span', 'quests-row-level', t('quests.level', { level: fmt(quest.level) })));
    row.appendChild(head);

    const progressText = quest.done === 1
        ? t('quests.done_label')
        : fmt(quest.progress) + ' / ' + fmt(quest.target);

    const sub = el('div', 'quests-row-sub',
        progressText + ' · ' + rewardText(quest.rewards));
    row.appendChild(sub);

    const bar = el('div', 'quests-bar');
    const fill = el('div', 'quests-bar-fill');
    const percent = quest.done === 1
        ? 100
        : Math.min(100, Math.floor(quest.progress * 100 / quest.target));
    fill.style.width = percent + '%';
    bar.appendChild(fill);
    row.appendChild(bar);

    if (quest.done === 1) {
        const claimBtn = el('button', 'quests-btn quests-btn-primary', t('quests.claim'));
        claimBtn.type = 'button';
        claimBtn.addEventListener('click', async function () {
            claimBtn.disabled = true;
            try {
                await claimQuest(quest.id, claimBtn);
            } finally {
                claimBtn.disabled = false;
            }
        });
        row.appendChild(claimBtn);
    }

    return row;
}

function buildSection(titleKey, listElement, rows) {
    const block = el('div', 'quests-section');
    block.appendChild(el('div', 'quests-section-head', t(titleKey)));

    listElement.replaceChildren();

    if (!rows || !rows.length) {
        listElement.appendChild(el('p', 'quests-empty', t('quests.empty')));
    } else {
        const frag = document.createDocumentFragment();
        for (let i = 0; i < rows.length; i++) {
            frag.appendChild(rows[i]);
        }
        listElement.appendChild(frag);
    }

    block.appendChild(listElement);
    return block;
}

function formatDailyTimer(seconds) {
    if (seconds <= 0) return t('quests.daily_soon');
    const h = Math.floor(seconds / 3600);
    const m = Math.floor((seconds % 3600) / 60);
    return t('quests.daily_timer', { h: String(h), m: String(m) });
}

function tickDailyTimer(nextDailyAt) {
    if (!dailyTimerEl) return;
    const remain = Math.floor(nextDailyAt - Date.now() / 1000);
    dailyTimerEl.textContent = formatDailyTimer(remain);
}

function render(data) {
    if (!screenMain) return;

    screenMain.replaceChildren();

    const regularRows = [];
    for (let i = 0; i < data.quests.length; i++) {
        regularRows.push(buildQuestRow(data.quests[i], false));
    }
    screenMain.appendChild(buildSection('quests.regular_title', questsEl = el('div', 'quests-list'), regularRows));

    const dailyRows = [];
    for (let i = 0; i < data.daily.length; i++) {
        dailyRows.push(buildQuestRow(data.daily[i], true));
    }
    screenMain.appendChild(buildSection('quests.daily_title', dailiesEl = el('div', 'quests-list'), dailyRows));

    dailyTimerEl = el('div', 'quests-daily-timer');
    screenMain.appendChild(dailyTimerEl);
    tickDailyTimer(data.next_daily_at);

    if (timerId) {
        clearInterval(timerId);
    }
    timerId = setInterval(() => tickDailyTimer(data.next_daily_at), 30000);
}

async function load() {
    if (!screenMain) return;

    screenMain.replaceChildren();
    screenMain.appendChild(el('p', 'quests-empty', t('game.loading')));

    try {
        const response = await sendAsyncMessage('quests_info', {});
        render(response && response.data ? response.data : { quests: [], daily: [], next_daily_at: 0 });
    } catch (err) {
        console.error('[game/client/js/game/quests.js] Error:', err);
        screenMain.replaceChildren();
        screenMain.appendChild(el('p', 'quests-empty', t('quests.failed')));
        showNotification(errMessage(err, 'quests.failed'), 'error');
    }
}

async function claimQuest(questId) {
    try {
        const response = await sendAsyncMessage('quests_claim', { quest_id: questId });
        const result = response && response.data;
        if (result) {
            showNotification(t('quests.claimed'), 'success', { silent: true });
            playStinger('stg_claim');
        }
        await load();
    } catch (err) {
        console.error('[game/client/js/game/quests.js] Error:', err);
        showNotification(errMessage(err, 'quests.claim_failed'), 'error');
    }
}

function resetState() {
    if (timerId) {
        clearInterval(timerId);
        timerId = null;
    }
    ctrl = null;
    screenMain = null;
    questsEl = null;
    dailiesEl = null;
    dailyTimerEl = null;
}

function open() {
    if (ctrl || !document.body) return;

    ctrl = createPanel({
        width: PANEL_WIDTH,
        title: t('quests.title'),
        subtitle: t('quests.subtitle'),
        id: 'quests-title',
        scene: 'quests',
        glyph,
        onClose: resetState
    });

    screenMain = el('div', 'panel-screen quests-screen');
    ctrl.addScreen(screenMain);
    ctrl.showScreen(screenMain);

    ctrl.focus(ctrl.closeButton);
    ctrl.open();

    load();
}

export function openQuests() {
    open();
}

export function onQuestPush() {
    if (ctrl && screenMain) {
        load();
    }
}