// client/js/game/clans.js
import { sendAsyncMessage } from '/js/game/websockets.js';
import { showNotification } from '/js/game/notifications.js';
import { dialogs } from '/js/game/dialogs.js';
import { openMailChat } from '/js/game/mail.js';
import { createPanel, el, appendEnergyCost, svgEl, t } from '/js/game/panels.js';
import { playStinger } from '/js/game/audio.js';

const PANEL_WIDTH = 420;
const ENERGY_COST = 1;
const CREATE_GOLD = 1000;
const MAX_NAME = 32;
const LIMIT_MEMBERS = 20;

let ctrl = null;
let ctx = null;
let screenMain = null;
let screenBans = null;
let screenMembers = null;
let screenQuests = null;
let screenSettings = null;
let currentInfo = null;
let searchInput = null;
let searchBtn = null;
let clanListEl = null;
let createInput = null;
let createBtn = null;
let depositsEl = null;
let membersEl = null;
let questsEl = null;
let depositInput = null;
let depositBtn = null;
let infoBtn = null;
let chatBtn = null;
let leaveBtn = null;
let dissolveBtn = null;
let bansBtn = null;
let bansListEl = null;
let settingsNameInput = null;
let settingsNameBtn = null;
let privacyBtn = null;
let privacyBlock = null;
let nameBlock = null;
let inviteCreateBtn = null;
let invitesEl = null;
let loading = false;

const formatters = new Map();
const dateFormatters = new Map();
const dateTimeFormatters = new Map();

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

function dateFormatter() {
    const locale = window.i18n && window.i18n.lang === 'ru' ? 'ru-RU' : 'en-US';
    let f = dateFormatters.get(locale);
    if (!f) {
        f = new Intl.DateTimeFormat(locale, { day: 'numeric', month: 'short', year: '2-digit' });
        dateFormatters.set(locale, f);
    }
    return f;
}

function formatDate(ts) {
    if (typeof ts !== 'number' || ts <= 0) return '';
    return dateFormatter().format(new Date(ts * 1000));
}

function dateTimeFormatter() {
    const locale = window.i18n && window.i18n.lang === 'ru' ? 'ru-RU' : 'en-US';
    let f = dateTimeFormatters.get(locale);
    if (!f) {
        f = new Intl.DateTimeFormat(locale, { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' });
        dateTimeFormatters.set(locale, f);
    }
    return f;
}

function formatDateTime(ts) {
    if (typeof ts !== 'number' || ts <= 0) return '';
    return dateTimeFormatter().format(new Date(ts * 1000));
}

function setEnabled(btn, enabled) {
    if (btn) btn.disabled = !enabled;
}

function glyph() {
    return [
        svgEl('path', { d: 'M6 16v-4a3 3 0 013-3h8a3 3 0 013 3v4', fill: 'none', stroke: 'currentColor', 'stroke-width': 1.5 }),
        svgEl('circle', { cx: 13, cy: 6, r: 2.5, fill: 'none', stroke: 'currentColor', 'stroke-width': 1.5 }),
        svgEl('path', { d: 'M3.5 16h19M8 16v3M18 16v3', fill: 'none', stroke: 'currentColor', 'stroke-width': 1.5 })
    ];
}

function roleKey(role) {
    if (role === 'leader') return 'clans.role_leader';
    if (role === 'deputy') return 'clans.role_deputy';
    return 'clans.role_member';
}

function canKick(actorRole, targetRole) {
    if (actorRole !== 'leader' && actorRole !== 'deputy') return false;
    if (targetRole === 'leader') return false;
    if (targetRole === 'deputy') return actorRole === 'leader';
    return true;
}

function errMessage(err, fallback) {
    return String(err && err.message || t(fallback));
}

function buildInviteLink(token) {
    return window.location.origin + window.location.pathname + '?invite=' + encodeURIComponent(token);
}

async function copyText(text) {
    try {
        await navigator.clipboard.writeText(text);
        return true;
    } catch (err) {
        console.error('[game/client/js/game/clans.js] Error:', err);
        const area = document.createElement('textarea');
        area.value = text;
        area.setAttribute('readonly', '');
        area.style.position = 'fixed';
        area.style.left = '-9999px';
        document.body.appendChild(area);
        area.select();
        let ok = false;
        try {
            ok = document.execCommand('copy');
        } catch (copyErr) {
            console.error('[game/client/js/game/clans.js] Error:', copyErr);
            ok = false;
        }
        area.remove();
        return ok;
    }
}

async function runAction(messageType, payload, busyBtn, reloadAfter) {
    if (loading) return null;
    setEnabled(busyBtn, false);
    loading = true;
    let result = null;
    try {
        const response = await sendAsyncMessage(messageType, payload);
        result = response && response.data;
        loading = false;
        if (reloadAfter) await load();
        else if (ctx && typeof ctx.refreshUserData === 'function') await ctx.refreshUserData();
        return result;
    } catch (err) {
        console.error('[game/client/js/game/clans.js] Error:', err);
        showNotification(errMessage(err, 'clans.action_failed'), 'error');
        setEnabled(busyBtn, true);
        return null;
    } finally {
        loading = false;
    }
}

function buildSwatch(color) {
    const swatch = el('span', 'clans-swatch');
    swatch.style.background = color || '#888';
    return swatch;
}

function buildClanRow(clan, myDeposits) {
    const row = el('div', 'clans-row');

    const info = el('div', 'clans-row-info');
    const name = el('span', 'clans-row-name');
    name.appendChild(buildSwatch(clan.color));
    name.appendChild(document.createTextNode(clan.name || ''));
    info.appendChild(name);
    info.appendChild(el('span', 'clans-row-sub', t('clans.leader_short', { name: clan.leader_name || '' })));
    info.appendChild(el('span', 'clans-row-sub',
        t('clans.members_short', { members: fmt(clan.members), limit: String(LIMIT_MEMBERS) }) +
        ' · ' + t('clans.bonus_short', { percent: fmt(clan.bonus) })));
    row.appendChild(info);

    const inClan = currentInfo && currentInfo.clan;
    const depositForClan = myDeposits && myDeposits.some(function (d) {
        return d.clan_id === clan.id;
    });

    if (!inClan && depositForClan) {
        row.appendChild(el('span', 'clans-status', t('clans.has_deposit')));
    }

    const joinBtn = el('button', 'clans-btn clans-btn-primary clans-row-btn', t('clans.join'));
    joinBtn.type = 'button';
    joinBtn.disabled = !!inClan || clan.members >= LIMIT_MEMBERS;
    joinBtn.addEventListener('click', function () {
        joinClan(clan.id, joinBtn);
    });
    row.appendChild(joinBtn);

    return row;
}

async function joinClan(clanId, btn) {
    const res = await runAction('clans_join', { clan_id: clanId }, btn, true);
    if (res) showNotification(t('clans.joined_ok'), 'success');
}

async function runSearch() {
    if (!clanListEl || loading) return;
    const query = searchInput ? String(searchInput.value || '').trim() : '';

    loading = true;
    setEnabled(searchBtn, false);
    clanListEl.replaceChildren();
    clanListEl.appendChild(el('p', 'clans-empty', t('game.loading')));

    try {
        const payload = query ? { query: query.slice(0, MAX_NAME) } : {};
        const response = await sendAsyncMessage('clans_list', payload);
        const clans = response && Array.isArray(response.data) ? response.data : [];
        clanListEl.replaceChildren();

        if (!clans.length) {
            clanListEl.appendChild(el('p', 'clans-empty', t('clans.empty_search')));
            return;
        }

        const frag = document.createDocumentFragment();
        const myDeposits = currentInfo && Array.isArray(currentInfo.deposits) ? currentInfo.deposits : null;
        for (let i = 0; i < clans.length; i++) {
            frag.appendChild(buildClanRow(clans[i], myDeposits));
        }
        clanListEl.appendChild(frag);
    } catch (err) {
        console.error('[game/client/js/game/clans.js] Error:', err);
        clanListEl.replaceChildren();
        clanListEl.appendChild(el('p', 'clans-empty', t('clans.empty_search')));
        showNotification(errMessage(err, 'clans.list_failed'), 'error');
    } finally {
        setEnabled(searchBtn, true);
        loading = false;
    }
}

async function createClan() {
    if (loading) return;
    const name = createInput ? String(createInput.value || '').trim() : '';
    if (!name) return;

    const confirmed = await dialogs.confirm({
        title: t('clans.create_confirm_title'),
        message: t('clans.create_confirm_message', { name: name }),
        rows: [
            { label: t('clans.create_price_label'), value: t('clans.create_price_value', { gold: fmt(CREATE_GOLD) }), accent: true }
        ],
        tone: 'info',
        confirmText: t('clans.create_btn'),
        cost: ENERGY_COST
    });
    if (!confirmed) return;

    const res = await runAction('clans_create', { name: name }, createBtn, true);
    if (res) {
        if (createInput) createInput.value = '';
        showNotification(t('clans.created_ok'), 'success', { silent: true });
        playStinger('stg_claim');
    }
}

function buildDepositRow(deposit) {
    const row = el('div', 'clans-row');

    const info = el('div', 'clans-row-info');
    info.appendChild(el('span', 'clans-row-name', deposit.clan_name || ('#' + deposit.clan_id)));
    info.appendChild(el('span', 'clans-row-sub', t('clans.deposit_amount', { amount: fmt(deposit.contribution) })));
    row.appendChild(info);

    return row;
}

function buildMemberRow(member) {
    const row = el('div', 'clans-member-row');

    const info = el('div', 'clans-row-info');
    const name = el('span', 'clans-row-name', member.username || String(member.user_id));
    info.appendChild(name);
    info.appendChild(el('span', 'clans-row-sub', t(roleKey(member.role)) +
        ' · ' + t('clans.contribution_short', { percent: fmt(member.percent) }) +
        ' · ' + formatDate(member.joined_at)));
    row.appendChild(info);

    const actions = el('div', 'clans-row-actions');
    const info2 = currentInfo;
    const myRole = info2 && info2.clan ? info2.clan.my_role : null;
    const isLeader = myRole === 'leader';
    const isSelf = member.user_id === (ctx && ctx.getUser ? (ctx.getUser() || {}).id : null);

    if (isLeader && !isSelf) {
        const transferBtn = el('button', 'clans-btn', t('clans.transfer'));
        transferBtn.type = 'button';
        transferBtn.addEventListener('click', function () {
            transferLeader(member.user_id, transferBtn);
        });
        actions.appendChild(transferBtn);
    }

    if (isLeader && member.role === 'member') {
        const promoteBtn = el('button', 'clans-btn', t('clans.promote'));
        promoteBtn.type = 'button';
        promoteBtn.addEventListener('click', function () {
            promoteMember(member.user_id, promoteBtn);
        });
        actions.appendChild(promoteBtn);
    }

    if (isLeader && member.role === 'deputy') {
        const demoteBtn = el('button', 'clans-btn', t('clans.demote'));
        demoteBtn.type = 'button';
        demoteBtn.addEventListener('click', function () {
            demoteMember(member.user_id, demoteBtn);
        });
        actions.appendChild(demoteBtn);
    }

    if (canKick(myRole, member.role) && !isSelf) {
        const kickBtn = el('button', 'clans-btn clans-btn-danger', t('clans.kick'));
        kickBtn.type = 'button';
        kickBtn.addEventListener('click', function () {
            kickMember(member.user_id, kickBtn);
        });
        actions.appendChild(kickBtn);
    }

    if (actions.childNodes.length > 0) row.appendChild(actions);

    return row;
}

async function kickMember(targetId, btn) {
    const res = await runAction('clans_kick', { user_id: targetId }, btn, true);
    if (res) showNotification(t('clans.kicked_ok'), 'success');
}

async function promoteMember(targetId, btn) {
    const res = await runAction('clans_promote', { user_id: targetId }, btn, true);
    if (res) showNotification(t('clans.promoted_ok'), 'success');
}

async function demoteMember(targetId, btn) {
    const res = await runAction('clans_demote', { user_id: targetId }, btn, true);
    if (res) showNotification(t('clans.demoted_ok'), 'success');
}

async function transferLeader(targetId, btn) {
    const confirmed = await dialogs.confirm({
        title: t('clans.transfer_confirm_title'),
        message: t('clans.transfer_confirm_message'),
        tone: 'warning',
        confirmText: t('clans.transfer')
    });
    if (!confirmed) return;

    const res = await runAction('clans_transfer', { user_id: targetId }, btn, true);
    if (res) showNotification(t('clans.transferred_ok'), 'success');
}

async function leaveClan() {
    const confirmed = await dialogs.confirm({
        title: t('clans.leave_confirm_title'),
        message: t('clans.leave_confirm_message'),
        tone: 'warning',
        confirmText: t('clans.leave')
    });
    if (!confirmed) return;

    const res = await runAction('clans_leave', {}, leaveBtn, true);
    if (res) showNotification(t('clans.left_ok'), 'success');
}

async function dissolveClan() {
    const confirmed = await dialogs.confirm({
        title: t('clans.dissolve_confirm_title'),
        message: t('clans.dissolve_confirm_message'),
        tone: 'danger',
        confirmText: t('clans.dissolve')
    });
    if (!confirmed) return;

    const res = await runAction('clans_dissolve', {}, dissolveBtn, true);
    if (res) showNotification(t('clans.dissolved_ok'), 'success');
}

async function depositCoins() {
    if (loading) return;
    const raw = depositInput ? String(depositInput.value || '').trim() : '';
    const amount = Number(raw);
    if (!raw || !Number.isInteger(amount) || amount < 1) {
        showNotification(t('clans.amount_invalid'), 'error');
        return;
    }

    const res = await runAction('clans_deposit', { amount: amount }, depositBtn, true);
    if (res) {
        if (depositInput) depositInput.value = '';
        showNotification(t('clans.deposited_ok'), 'success');
    }
}

function formatMaintenance(total) {
    const days = Math.floor(total / 86400);
    const hours = Math.floor((total % 86400) / 3600);
    const minutes = Math.floor((total % 3600) / 60);
    const parts = [];
    if (days > 0) parts.push(days + t('clans.info_d'));
    if (days > 0 || hours > 0) parts.push(hours + t('clans.info_h'));
    parts.push(minutes + t('clans.info_m'));
    return parts.join(' ');
}

function showClanInfo() {
    const nextAt = currentInfo && Number.isInteger(currentInfo.next_maintenance_at)
        ? currentInfo.next_maintenance_at : null;
    const rows = [];

    if (nextAt) {
        const remain = nextAt - Math.floor(Date.now() / 1000);
        const value = remain > 0
            ? t('clans.info_next_value', { time: formatMaintenance(remain) })
            : t('clans.info_soon');
        rows.push({ label: t('clans.info_next_label'), value: value, accent: true });
    }

    dialogs.alert({
        title: t('clans.info_title'),
        message: t('clans.info_message'),
        rows: rows,
        tone: 'info',
        confirmText: t('clans.info_ok')
    });
}

function buildQuestRow(quest) {
    const row = el('div', 'clans-quest-row');

    const head = el('div', 'clans-quest-head');
    head.appendChild(el('span', 'clans-quest-name', t('clans.quest_' + quest.quest_key)));
    head.appendChild(el('span', 'clans-quest-level', t('clans.quest_level', { level: fmt(quest.level) })));
    row.appendChild(head);

    const rewardParts = [];
    if (quest.rewards.wood > 0) rewardParts.push(t('clans.res_wood', { n: fmt(quest.rewards.wood) }));
    if (quest.rewards.stone > 0) rewardParts.push(t('clans.res_stone', { n: fmt(quest.rewards.stone) }));
    if (quest.rewards.iron > 0) rewardParts.push(t('clans.res_iron', { n: fmt(quest.rewards.iron) }));
    if (quest.rewards.gold > 0) rewardParts.push(t('clans.res_gold', { n: fmt(quest.rewards.gold) }));

    const sub = el('div', 'clans-quest-sub',
        fmt(quest.progress) + ' / ' + fmt(quest.requirement) +
        ' · ' + t('clans.quest_energy', { n: fmt(quest.energy) }) +
        ' · ' + rewardParts.join(', '));
    row.appendChild(sub);

    const bar = el('div', 'clans-quest-bar');
    const fill = el('div', 'clans-quest-fill');
    let percent = 0;
    if (quest.requirement > 0) {
        percent = Math.min(100, Math.floor(quest.progress * 100 / quest.requirement));
    }
    fill.style.width = percent + '%';
    bar.appendChild(fill);
    row.appendChild(bar);

    return row;
}

function buildMyClanScreen(info) {
    const clan = info.clan;
    const frag = document.createDocumentFragment();

    const head = el('div', 'clans-head');
    const title = el('div', 'clans-head-name');
    title.appendChild(buildSwatch(clan.color));
    title.appendChild(document.createTextNode(clan.name || ''));
    title.appendChild(el('span', 'clans-type-badge ' + (clan.private ? 'clans-type-private' : 'clans-type-public'),
        t(clan.private ? 'clans.type_private' : 'clans.type_public')));
    head.appendChild(title);

    const bonusPercent = clan.bonus ? clan.bonus.percent : 0;
    const nextThreshold = clan.bonus ? clan.bonus.next_threshold : null;
    const nextText = nextThreshold
        ? t('clans.bonus_next', { percent: fmt(bonusPercent), left: fmt(nextThreshold - clan.bank) })
        : t('clans.bonus_max', { percent: fmt(bonusPercent) });

    head.appendChild(el('div', 'clans-head-sub', t('clans.members_short', { members: fmt(info.members.length), limit: String(LIMIT_MEMBERS) })));
    head.appendChild(el('div', 'clans-head-sub', t('clans.bank_value', { bank: fmt(clan.bank) })));
    head.appendChild(el('div', 'clans-head-sub', nextText));
    head.appendChild(el('div', 'clans-head-sub', t('clans.my_contribution',
        { amount: fmt(clan.my_contribution), percent: fmt(clan.bank > 0 ? Math.floor(clan.my_contribution * 100 / clan.bank + 0.5) : 0) })));
    frag.appendChild(head);

    const actions = el('div', 'clans-actions');

    const membersBtn = el('button', 'clans-btn', t('clans.members_title'));
    membersBtn.type = 'button';
    membersBtn.addEventListener('click', showMembersScreen);
    actions.appendChild(membersBtn);

    const questsBtn = el('button', 'clans-btn', t('clans.quests_title'));
    questsBtn.type = 'button';
    questsBtn.addEventListener('click', showQuestsScreen);
    actions.appendChild(questsBtn);

    infoBtn = el('button', 'clans-btn', t('clans.info_btn'));
    infoBtn.type = 'button';
    infoBtn.addEventListener('click', showClanInfo);
    actions.appendChild(infoBtn);

    chatBtn = el('button', 'clans-btn clans-btn-primary', t('clans.chat_btn'));
    chatBtn.type = 'button';
    chatBtn.addEventListener('click', function () {
        openMailChat(clan.chat_conversation_id, clan.name);
    });
    actions.appendChild(chatBtn);

    if (clan.my_role === 'leader' || clan.my_role === 'deputy') {
        const settingsBtn = el('button', 'clans-btn', t('clans.settings_btn'));
        settingsBtn.type = 'button';
        settingsBtn.addEventListener('click', function () {
            showSettingsScreen();
        });
        actions.appendChild(settingsBtn);
    }

    if (clan.my_role === 'leader') {
        bansBtn = el('button', 'clans-btn', t('clans.bans_btn'));
        bansBtn.type = 'button';
        bansBtn.addEventListener('click', function () {
            showBansScreen();
        });
        actions.appendChild(bansBtn);

        dissolveBtn = el('button', 'clans-btn clans-btn-danger', t('clans.dissolve'));
        dissolveBtn.type = 'button';
        dissolveBtn.addEventListener('click', dissolveClan);
        actions.appendChild(dissolveBtn);
    } else {
        leaveBtn = el('button', 'clans-btn clans-btn-danger', t('clans.leave'));
        leaveBtn.type = 'button';
        leaveBtn.addEventListener('click', leaveClan);
        actions.appendChild(leaveBtn);
    }

    frag.appendChild(actions);

    const depositBlock = el('div', 'clans-deposit-block');
    depositBlock.appendChild(el('div', 'clans-section-head', t('clans.deposit_title')));

    const depositRow = el('div', 'clans-toolbar');
    depositInput = el('input', 'clans-input');
    depositInput.type = 'number';
    depositInput.min = '1';
    depositInput.placeholder = t('clans.deposit_placeholder');
    depositRow.appendChild(depositInput);

    depositBtn = el('button', 'clans-btn', t('clans.deposit_btn'));
    depositBtn.type = 'button';
    appendEnergyCost(depositBtn, ENERGY_COST);
    depositBtn.addEventListener('click', depositCoins);
    depositRow.appendChild(depositBtn);
    depositBlock.appendChild(depositRow);

    frag.appendChild(depositBlock);

    return frag;
}

function buildNoClanScreen(info) {
    const frag = document.createDocumentFragment();

    const toolbar = el('div', 'clans-toolbar');
    searchInput = el('input', 'clans-input');
    searchInput.type = 'text';
    searchInput.maxLength = MAX_NAME;
    searchInput.placeholder = t('clans.search_placeholder');
    searchInput.setAttribute('aria-label', t('clans.search_placeholder'));
    searchInput.addEventListener('keydown', function (event) {
        if (event.key === 'Enter') {
            event.preventDefault();
            runSearch();
        }
    });
    toolbar.appendChild(searchInput);

    searchBtn = el('button', 'clans-btn', t('clans.search'));
    searchBtn.type = 'button';
    searchBtn.addEventListener('click', runSearch);
    toolbar.appendChild(searchBtn);
    frag.appendChild(toolbar);

    clanListEl = el('div', 'clans-list');
    clanListEl.appendChild(el('p', 'clans-empty', t('game.loading')));
    frag.appendChild(clanListEl);

    frag.appendChild(el('div', 'clans-section-head', t('clans.create_title')));
    const createRow = el('div', 'clans-toolbar');
    createInput = el('input', 'clans-input');
    createInput.type = 'text';
    createInput.maxLength = MAX_NAME;
    createInput.placeholder = t('clans.create_placeholder');
    createRow.appendChild(createInput);

    createBtn = el('button', 'clans-btn clans-btn-primary', t('clans.create_btn'));
    createBtn.type = 'button';
    appendEnergyCost(createBtn, ENERGY_COST);
    createBtn.addEventListener('click', createClan);
    createRow.appendChild(createBtn);
    frag.appendChild(createRow);
    frag.appendChild(el('p', 'clans-note', t('clans.create_price', { gold: fmt(CREATE_GOLD) })));

    const infoRow = el('div', 'clans-toolbar');
    infoBtn = el('button', 'clans-btn', t('clans.info_btn'));
    infoBtn.type = 'button';
    infoBtn.addEventListener('click', showClanInfo);
    infoRow.appendChild(infoBtn);
    frag.appendChild(infoRow);

    if (Array.isArray(info.deposits) && info.deposits.length > 0) {
        frag.appendChild(el('div', 'clans-section-head', t('clans.deposits_title')));
        depositsEl = el('div', 'clans-list');
        const depositsFrag = document.createDocumentFragment();
        for (let i = 0; i < info.deposits.length; i++) {
            depositsFrag.appendChild(buildDepositRow(info.deposits[i]));
        }
        depositsEl.appendChild(depositsFrag);
        frag.appendChild(depositsEl);
    }

    return frag;
}

async function load() {
    if (!screenMain || loading) return;

    loading = true;
    screenMain.replaceChildren();
    screenMain.appendChild(el('p', 'clans-empty', t('game.loading')));

    try {
        const response = await sendAsyncMessage('clans_info');
        currentInfo = response && response.data ? response.data : {};

        screenMain.replaceChildren();

        if (currentInfo.clan) {
            screenMain.appendChild(buildMyClanScreen(currentInfo));
        } else {
            screenMain.appendChild(buildNoClanScreen(currentInfo));
        }

        if (ctx && typeof ctx.refreshUserData === 'function') {
            await ctx.refreshUserData();
        }
    } catch (err) {
        console.error('[game/client/js/game/clans.js] Error:', err);
        screenMain.replaceChildren();
        screenMain.appendChild(el('p', 'clans-empty', t('clans.info_failed')));
        showNotification(errMessage(err, 'clans.info_failed'), 'error');
    }

    loading = false;

    if (!currentInfo || !currentInfo.clan) {
        runSearch();
    }
}

async function loadBans() {
    if (!bansListEl) return;
    bansListEl.replaceChildren();
    bansListEl.appendChild(el('p', 'clans-empty', t('game.loading')));

    try {
        const response = await sendAsyncMessage('clans_bans');
        const bans = response && Array.isArray(response.data) ? response.data : [];
        bansListEl.replaceChildren();

        if (!bans.length) {
            bansListEl.appendChild(el('p', 'clans-empty', t('clans.bans_empty')));
            return;
        }

        const frag = document.createDocumentFragment();
        for (let i = 0; i < bans.length; i++) {
            frag.appendChild(buildBanRow(bans[i]));
        }
        bansListEl.appendChild(frag);
    } catch (err) {
        console.error('[game/client/js/game/clans.js] Error:', err);
        bansListEl.replaceChildren();
        bansListEl.appendChild(el('p', 'clans-empty', t('clans.bans_empty')));
        showNotification(errMessage(err, 'clans.bans_failed'), 'error');
    }
}

function buildBanRow(ban) {
    const row = el('div', 'clans-row');

    const info = el('div', 'clans-row-info');
    info.appendChild(el('span', 'clans-row-name', ban.username || String(ban.user_id)));
    info.appendChild(el('span', 'clans-row-sub', t('clans.kicked_by', { name: ban.kicker_name || '' }) + ' · ' + formatDate(ban.banned_at)));
    row.appendChild(info);

    const unbanBtn = el('button', 'clans-btn clans-btn-primary clans-row-btn', t('clans.unban'));
    unbanBtn.type = 'button';
    unbanBtn.addEventListener('click', function () {
        unbanPlayer(ban.user_id, unbanBtn);
    });
    row.appendChild(unbanBtn);

    return row;
}

async function unbanPlayer(targetId, btn) {
    const res = await runAction('clans_unban', { user_id: targetId }, btn, false);
    if (res) {
        showNotification(t('clans.unbanned_ok'), 'success');
        loadBans();
    }
}

function buildMembersScreen() {
    screenMembers = el('div', 'panel-screen clans-screen');

    const backBtn = el('button', 'clans-btn', t('clans.back'));
    backBtn.type = 'button';
    backBtn.addEventListener('click', function () {
        ctrl.setTitle(t('clans.title'));
        ctrl.showScreen(screenMain);
    });
    screenMembers.appendChild(backBtn);

    screenMembers.appendChild(el('div', 'clans-section-head', t('clans.members_title')));
    membersEl = el('div', 'clans-list');
    screenMembers.appendChild(membersEl);

    return screenMembers;
}

function showMembersScreen() {
    if (!ctrl || !screenMembers) return;
    ctrl.setTitle(t('clans.members_title'));
    ctrl.showScreen(screenMembers);
    membersEl.replaceChildren();
    if (!currentInfo || !currentInfo.clan) return;
    const frag = document.createDocumentFragment();
    for (let i = 0; i < currentInfo.members.length; i++) {
        frag.appendChild(buildMemberRow(currentInfo.members[i]));
    }
    membersEl.appendChild(frag);
}

function buildQuestsScreen() {
    screenQuests = el('div', 'panel-screen clans-screen');

    const backBtn = el('button', 'clans-btn', t('clans.back'));
    backBtn.type = 'button';
    backBtn.addEventListener('click', function () {
        ctrl.setTitle(t('clans.title'));
        ctrl.showScreen(screenMain);
    });
    screenQuests.appendChild(backBtn);

    screenQuests.appendChild(el('div', 'clans-section-head', t('clans.quests_title')));
    questsEl = el('div', 'clans-list');
    screenQuests.appendChild(questsEl);

    return screenQuests;
}

function showQuestsScreen() {
    if (!ctrl || !screenQuests) return;
    ctrl.setTitle(t('clans.quests_title'));
    ctrl.showScreen(screenQuests);
    questsEl.replaceChildren();
    if (!currentInfo || !currentInfo.clan) return;
    const frag = document.createDocumentFragment();
    for (let i = 0; i < currentInfo.quests.length; i++) {
        frag.appendChild(buildQuestRow(currentInfo.quests[i]));
    }
    questsEl.appendChild(frag);
}

function buildBansScreen() {
    screenBans = el('div', 'panel-screen clans-screen');

    const backBtn = el('button', 'clans-btn', t('clans.back'));
    backBtn.type = 'button';
    backBtn.addEventListener('click', function () {
        ctrl.setTitle(t('clans.title'));
        ctrl.showScreen(screenMain);
    });
    screenBans.appendChild(backBtn);

    screenBans.appendChild(el('div', 'clans-section-head', t('clans.bans_title')));
    bansListEl = el('div', 'clans-list');
    screenBans.appendChild(bansListEl);

    return screenBans;
}

function showBansScreen() {
    if (!ctrl || !screenBans) return;
    ctrl.setTitle(t('clans.bans_title'));
    ctrl.showScreen(screenBans);
    loadBans();
}

async function saveSettingsName() {
    if (loading) return;
    const name = settingsNameInput ? String(settingsNameInput.value || '').trim() : '';
    if (!name) {
        showNotification(t('clans.name_invalid'), 'error');
        return;
    }

    const res = await runAction('clans_settings', { name: name }, settingsNameBtn, true);
    if (res) showNotification(t('clans.settings_saved'), 'success');
}

function updatePrivacyBtn() {
    if (!privacyBtn) return;
    const clan = currentInfo && currentInfo.clan;
    if (!clan) return;
    privacyBtn.textContent = clan.private ? t('clans.settings_public_btn') : t('clans.settings_private_btn');
}

async function togglePrivacy() {
    const clan = currentInfo && currentInfo.clan;
    if (!clan || loading) return;
    const target = !clan.private;

    const confirmed = await dialogs.confirm({
        title: t(target ? 'clans.private_confirm_title' : 'clans.public_confirm_title'),
        message: t(target ? 'clans.private_confirm_message' : 'clans.public_confirm_message'),
        tone: 'warning',
        confirmText: t(target ? 'clans.settings_private_btn' : 'clans.settings_public_btn')
    });
    if (!confirmed) return;

    const res = await runAction('clans_settings', { private: target }, privacyBtn, true);
    if (res) {
        showNotification(t(target ? 'clans.private_on_ok' : 'clans.private_off_ok'), 'success');
        updatePrivacyBtn();
    }
}

function buildInviteRow(invite) {
    const row = el('div', 'clans-row');

    const info = el('div', 'clans-row-info');
    info.appendChild(el('span', 'clans-invite-token', invite.token));
    info.appendChild(el('span', 'clans-row-sub', t('clans.invite_expires', { date: formatDateTime(invite.expires_at) })));
    row.appendChild(info);

    const copyBtn = el('button', 'clans-btn clans-btn-primary clans-row-btn', t('clans.invite_copy'));
    copyBtn.type = 'button';
    copyBtn.addEventListener('click', function () {
        copyInvite(invite.token);
    });
    row.appendChild(copyBtn);

    return row;
}

async function copyInvite(token) {
    const ok = await copyText(buildInviteLink(token));
    if (ok) showNotification(t('clans.invite_copied'), 'success');
    else showNotification(t('clans.invite_copy_failed'), 'error');
}

async function loadInvites() {
    if (!invitesEl) return;
    invitesEl.replaceChildren();
    invitesEl.appendChild(el('p', 'clans-empty', t('game.loading')));

    try {
        const response = await sendAsyncMessage('clans_invite_list');
        const invites = response && Array.isArray(response.data) ? response.data : [];
        invitesEl.replaceChildren();

        if (!invites.length) {
            invitesEl.appendChild(el('p', 'clans-empty', t('clans.invites_empty')));
            return;
        }

        const frag = document.createDocumentFragment();
        for (let i = 0; i < invites.length; i++) {
            frag.appendChild(buildInviteRow(invites[i]));
        }
        invitesEl.appendChild(frag);
    } catch (err) {
        console.error('[game/client/js/game/clans.js] Error:', err);
        invitesEl.replaceChildren();
        invitesEl.appendChild(el('p', 'clans-empty', t('clans.invites_empty')));
        showNotification(errMessage(err, 'clans.invite_failed'), 'error');
    }
}

async function createInvite() {
    if (loading) return;
    const res = await runAction('clans_invite_create', {}, inviteCreateBtn, false);
    if (!res || !res.token) return;

    const ok = await copyText(buildInviteLink(res.token));
    if (ok) {
        showNotification(t('clans.invite_created'), 'success');
    } else {
        dialogs.alert({
            title: t('clans.invite_created_title'),
            message: buildInviteLink(res.token),
            confirmText: t('clans.info_ok')
        });
    }
    loadInvites();
}

function buildSettingsScreen() {
    screenSettings = el('div', 'panel-screen clans-screen');

    const backBtn = el('button', 'clans-btn', t('clans.back'));
    backBtn.type = 'button';
    backBtn.addEventListener('click', function () {
        ctrl.setTitle(t('clans.title'));
        ctrl.showScreen(screenMain);
    });
    screenSettings.appendChild(backBtn);

    screenSettings.appendChild(el('div', 'clans-section-head', t('clans.settings_title')));

    nameBlock = el('div', 'clans-deposit-block');
    nameBlock.appendChild(el('div', 'clans-section-head', t('clans.settings_name_title')));
    const nameRow = el('div', 'clans-toolbar');
    settingsNameInput = el('input', 'clans-input');
    settingsNameInput.type = 'text';
    settingsNameInput.maxLength = MAX_NAME;
    settingsNameInput.placeholder = t('clans.create_placeholder');
    settingsNameInput.setAttribute('aria-label', t('clans.settings_name_title'));
    nameRow.appendChild(settingsNameInput);

    settingsNameBtn = el('button', 'clans-btn', t('clans.settings_save'));
    settingsNameBtn.type = 'button';
    settingsNameBtn.addEventListener('click', saveSettingsName);
    nameRow.appendChild(settingsNameBtn);
    nameBlock.appendChild(nameRow);
    screenSettings.appendChild(nameBlock);

    privacyBlock = el('div', 'clans-deposit-block');
    privacyBlock.appendChild(el('div', 'clans-section-head', t('clans.settings_private_title')));
    privacyBtn = el('button', 'clans-btn', '');
    privacyBtn.type = 'button';
    privacyBtn.addEventListener('click', togglePrivacy);
    privacyBlock.appendChild(privacyBtn);
    privacyBlock.appendChild(el('p', 'clans-note', t('clans.settings_private_note')));
    screenSettings.appendChild(privacyBlock);

    const inviteBlock = el('div', 'clans-deposit-block');
    inviteBlock.appendChild(el('div', 'clans-section-head', t('clans.settings_invites_title')));
    const inviteRow = el('div', 'clans-toolbar');
    inviteCreateBtn = el('button', 'clans-btn clans-btn-primary', t('clans.invite_create_btn'));
    inviteCreateBtn.type = 'button';
    inviteCreateBtn.addEventListener('click', createInvite);
    inviteRow.appendChild(inviteCreateBtn);
    inviteBlock.appendChild(inviteRow);
    inviteBlock.appendChild(el('p', 'clans-note', t('clans.invite_note')));
    invitesEl = el('div', 'clans-list');
    inviteBlock.appendChild(invitesEl);
    screenSettings.appendChild(inviteBlock);

    return screenSettings;
}

function showSettingsScreen() {
    if (!ctrl || !screenSettings) return;
    const clan = currentInfo && currentInfo.clan;
    if (!clan) return;

    const isLeader = clan.my_role === 'leader';
    const isDeputy = clan.my_role === 'deputy';
    if (!isLeader && !isDeputy) return;

    if (nameBlock) nameBlock.style.display = isLeader ? '' : 'none';
    if (privacyBlock) privacyBlock.style.display = isLeader ? '' : 'none';
    if (settingsNameInput) settingsNameInput.value = clan.name || '';
    updatePrivacyBtn();

    ctrl.setTitle(t('clans.settings_title'));
    ctrl.showScreen(screenSettings);
    loadInvites();
}

function resetState() {
    ctrl = null;
    ctx = null;
    screenMain = null;
    screenBans = null;
    screenMembers = null;
    screenQuests = null;
    screenSettings = null;
    currentInfo = null;
    searchInput = null;
    searchBtn = null;
    clanListEl = null;
    createInput = null;
    createBtn = null;
    depositsEl = null;
    membersEl = null;
    questsEl = null;
    depositInput = null;
    depositBtn = null;
    infoBtn = null;
    chatBtn = null;
    leaveBtn = null;
    dissolveBtn = null;
    bansBtn = null;
    bansListEl = null;
    settingsNameInput = null;
    settingsNameBtn = null;
    privacyBtn = null;
    privacyBlock = null;
    nameBlock = null;
    inviteCreateBtn = null;
    invitesEl = null;
    loading = false;
}

function open(context) {
    if (ctrl || !document.body) return;
    ctx = context || null;

    ctrl = createPanel({
        width: PANEL_WIDTH,
        title: t('clans.title'),
        subtitle: t('clans.subtitle'),
        id: 'clans-title',
        scene: 'clans',
        glyph,
        onClose: resetState
    });

    screenMain = el('div', 'panel-screen clans-screen');
    screenBans = buildBansScreen();
    screenMembers = buildMembersScreen();
    screenQuests = buildQuestsScreen();
    screenSettings = buildSettingsScreen();

    ctrl.addScreen(screenMain);
    ctrl.addScreen(screenMembers);
    ctrl.addScreen(screenQuests);
    ctrl.addScreen(screenBans);
    ctrl.addScreen(screenSettings);
    ctrl.showScreen(screenMain);

    ctrl.focus(ctrl.closeButton);
    ctrl.open();

    load();
}

export function openClans(context) {
    open(context);
}