// client/js/game/market.js
import { sendAsyncMessage } from '/js/game/websockets.js';
import { showNotification } from '/js/game/notifications.js';
import { appendEnergyCost, createPanel, el, svgEl, t } from '/js/game/panels.js';
import { playSfx, playStinger } from '/js/game/audio.js';

const PANEL_WIDTH = 420;
const ENERGY_COST = 1;
const COMMISSION = 20;
const MAX_AMOUNT = 1000000000;
const MAX_PRICE = 1000000;
const FALLBACK_IDS = { wood: 0, stone: 1, iron: 2, gold: 3 };
const FALLBACK_PRICES = { wood: 1, stone: 1.5, iron: 2.5, gold: 5 };

const RESOURCES = [
    { key: 'wood', icon: 'res/images/other/icon_wood.png' },
    { key: 'stone', icon: 'res/images/other/icon_stone.png' },
    { key: 'iron', icon: 'res/images/other/icon_iron.png' },
    { key: 'gold', icon: 'res/images/other/icon_gold.png' }
];

let ctrl = null;
let ctx = null;
let user = null;
let screenMain = null;
let screenLot = null;
let screenCreate = null;
let screenMy = null;
let currentScreen = null;
let activeResource = RESOURCES[0];
let activeLot = null;
let lots = [];
let loading = false;

let instantRows = new Map();
let instantTotalEl = null;
let instantRoomEl = null;
let instantSellBtn = null;

let resourceTabBtns = [];
let marketListEl = null;
let marketFilterInput = null;

let lotIconEl = null;
let lotNameEl = null;
let lotSellerEl = null;
let lotPriceEl = null;
let lotAmountEl = null;
let lotBuyInput = null;
let lotCostEl = null;
let lotGainEl = null;
let lotBuyBtn = null;
let lotCancelBtn = null;
let lotBuyBlock = null;
let lotOwnBlock = null;

let createIconEl = null;
let createNameEl = null;
let createAmountInput = null;
let createPriceInput = null;
let createCostEl = null;
let createGainEl = null;
let createLimitEl = null;
let createSubmitBtn = null;

let myListEl = null;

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

function idOf(resource) {
    const typeIds = ctx && ctx.states && ctx.states.resource && ctx.states.resource.type_id;
    const value = typeIds instanceof Map ? typeIds.get(resource.key) : typeIds ? typeIds[resource.key] : undefined;
    return typeof value === 'number' ? value : FALLBACK_IDS[resource.key];
}

function priceOf(resource) {
    const prices = ctx && ctx.states && ctx.states.resource && ctx.states.resource.price;
    const id = idOf(resource);
    const value = prices instanceof Map ? prices.get(id) : prices ? prices[id] : undefined;
    return typeof value === 'number' ? value : FALLBACK_PRICES[resource.key];
}

function resourceById(id) {
    for (let i = 0; i < RESOURCES.length; i++) {
        if (idOf(RESOURCES[i]) === id) return RESOURCES[i];
    }
    return null;
}

function resourceName(resource) {
    return t('game.' + resource.key);
}

function resourceIcon(resource) {
    const img = document.createElement('img');
    img.src = resource.icon;
    img.alt = '';
    img.draggable = false;
    return img;
}

function parseInputValue(input, max) {
    if (!input) return 0;
    const n = Math.floor(Number(input.value));
    if (!Number.isFinite(n) || n <= 0) return 0;
    return Math.min(n, max);
}

function ownedOf(resource) {
    if (!user) return 0;
    const value = user[resource.key];
    if (typeof value !== 'number' || value <= 0) return 0;
    return Math.floor(value);
}

function clampInput(input, max) {
    if (!input) return;
    const raw = Number(input.value);
    if (!Number.isFinite(raw) || raw <= max) return;
    input.value = max > 0 ? String(max) : '';
}

function saleGain(total) {
    return Math.floor(total * (100 - COMMISSION) / 100);
}

function setEnabled(btn, enabled) {
    if (btn) btn.disabled = !enabled;
}

function glyph() {
    return [
        svgEl('rect', { x: 3.5, y: 5.5, width: 17, height: 13, rx: 1.5, fill: 'none', stroke: 'currentColor', 'stroke-width': 1.5 }),
        svgEl('path', { d: 'M8 5.5v6h8v-6', fill: 'none', stroke: 'currentColor', 'stroke-width': 1.5 }),
        svgEl('path', { d: 'M7.5 12l4.5 3 4.5-3', fill: 'none', stroke: 'currentColor', 'stroke-width': 1.5 })
    ];
}

async function refreshUser() {
    if (ctx && ctx.refreshUserData) {
        try {
            user = await ctx.refreshUserData();
            return;
        } catch (err) {
            console.error('[game/client/js/game/market.js] Error:', err);
            user = null;
        }
    }
    if (ctx && ctx.getUser) user = ctx.getUser();
}

function updateInstant() {
    const money = user && typeof user.money === 'number' ? user.money : 0;
    const limit = user && typeof user.limit_money === 'number' ? user.limit_money : 0;
    const room = Math.max(0, limit - money);
    const maxEarned = Math.floor(limit - money) + 1;

    let total = 0;

    for (let i = 0; i < RESOURCES.length; i++) {
        const resource = RESOURCES[i];
        const row = instantRows.get(resource.key);
        if (!row) continue;
        const price = priceOf(resource);
        const owned = ownedOf(resource);
        const budget = maxEarned - total;
        const byBudget = price > 0 && budget > 0 ? Math.floor(budget / price) : 0;
        const max = Math.max(0, Math.min(owned, byBudget));
        clampInput(row.input, max);
        row.input.max = String(max);
        const value = parseInputValue(row.input, max);
        const gain = Math.floor(value * price);
        row.gain.textContent = gain > 0 ? '+' + fmt(gain) : '';
        total += value * price;
    }

    const earned = Math.floor(total);
    instantTotalEl.textContent = t('market.instant_total', { count: fmt(earned) });
    instantRoomEl.textContent = t('market.instant_room', { count: fmt(room) });

    setEnabled(instantSellBtn, earned > 0 && earned <= maxEarned);
}

async function sellInstant() {
    updateInstant();
    if (!instantSellBtn || instantSellBtn.disabled) return;
    const amounts = {};

    for (let i = 0; i < RESOURCES.length; i++) {
        const resource = RESOURCES[i];
        const row = instantRows.get(resource.key);
        const value = row ? parseInputValue(row.input, ownedOf(resource)) : 0;
        if (value > 0) amounts[resource.key] = value;
    }

    if (!Object.keys(amounts).length) {
        showNotification(t('market.nothing_to_sell'), 'error');
        return;
    }

    setEnabled(instantSellBtn, false);
    try {
        const response = await sendAsyncMessage('market_instant_sell', amounts);
        const earned = response && response.data || 0;
        showNotification(t('market.instant_earned', { count: fmt(earned) }), 'success', { silent: true });
        playStinger('stg_claim');
        for (let i = 0; i < RESOURCES.length; i++) {
            const row = instantRows.get(RESOURCES[i].key);
            if (row) row.input.value = '';
        }
        await refreshUser();
    } catch (err) {
        console.error('[game/client/js/game/market.js] Error:', err);
        showNotification(String(err && err.message || t('market.instant_failed')), 'error');
    }
    updateInstant();
}

function buildInstantScreen(parent) {
    const note = el('p', 'market-note', t('market.instant_note'));
    parent.appendChild(note);

    const rows = el('div', 'market-res-rows');

    for (let i = 0; i < RESOURCES.length; i++) {
        const resource = RESOURCES[i];
        const row = el('div', 'market-res-row');

        const head = el('div', 'market-res-head');
        head.appendChild(resourceIcon(resource));
        const nameWrap = el('div', 'market-res-name');
        nameWrap.appendChild(el('span', 'market-res-title', resourceName(resource)));
        nameWrap.appendChild(el('span', 'market-res-price', '×' + priceOf(resource)));
        head.appendChild(nameWrap);
        row.appendChild(head);

        const input = el('input', 'market-res-input');
        input.type = 'number';
        input.min = '0';
        input.max = String(MAX_AMOUNT);
        input.step = '1';
        input.inputMode = 'numeric';
        input.placeholder = '0';
        input.setAttribute('aria-label', t('market.amount_label') + ' — ' + resourceName(resource));
        input.addEventListener('input', updateInstant);
        row.appendChild(input);

        const gain = el('span', 'market-res-gain');
        row.appendChild(gain);

        rows.appendChild(row);
        instantRows.set(resource.key, { input: input, gain: gain });
    }

    parent.appendChild(rows);

    const footer = el('div', 'market-footer');
    instantRoomEl = el('span', 'market-room', '');
    footer.appendChild(instantRoomEl);
    instantTotalEl = el('span', 'market-total', '');
    footer.appendChild(instantTotalEl);

    instantSellBtn = el('button', 'market-btn market-btn-primary market-sell-btn', t('market.instant_sell'));
    instantSellBtn.type = 'button';
    appendEnergyCost(instantSellBtn, ENERGY_COST);
    instantSellBtn.addEventListener('click', sellInstant);
    footer.appendChild(instantSellBtn);

    parent.appendChild(footer);
}

function updateLotCost() {
    if (!activeLot) return;
    const amount = parseInputValue(lotBuyInput, activeLot.amount);
    const cost = amount * activeLot.price;
    lotCostEl.textContent = t('market.buy_cost', { count: fmt(cost) });
    const own = user && typeof user.id === 'number' && user.id === activeLot.seller_id;
    lotGainEl.textContent = own ? t('market.gain', { count: fmt(saleGain(cost)) }) : '';
    setEnabled(lotBuyBtn, amount > 0);
    setEnabled(lotCancelBtn, activeLot.amount > 0);
}

async function buyLot() {
    if (!activeLot || !lotBuyBtn || lotBuyBtn.disabled) return;
    const amount = parseInputValue(lotBuyInput, activeLot.amount);
    if (amount <= 0) return;

    setEnabled(lotBuyBtn, false);
    try {
        const response = await sendAsyncMessage('market_buy', { lot_id: activeLot.id, amount: amount });
        const remaining = response && typeof response.data === 'number' ? response.data : 0;
        showNotification(t('market.bought', { count: fmt(amount), cost: fmt(amount * activeLot.price) }), 'success', { silent: true });
        playStinger('stg_claim');
        await refreshUser();
        await loadMarket();
        if (remaining > 0 && activeLot) {
            activeLot.amount = remaining;
            showLot(activeLot);
        } else {
            showMain();
        }
    } catch (err) {
        console.error('[game/client/js/game/market.js] Error:', err);
        showNotification(String(err && err.message || t('market.buy_failed')), 'error');
        setEnabled(lotBuyBtn, true);
    }
}

async function cancelLot(lotId, btn) {
    setEnabled(btn, false);
    try {
        const response = await sendAsyncMessage('market_cancel', { lot_id: lotId });
        const refund = response && typeof response.data === 'number' ? response.data : 0;
        showNotification(t('market.cancelled', { count: fmt(refund) }), 'success');
        activeLot = null;
        await refreshUser();
        await loadMarket();
        showMain();
    } catch (err) {
        console.error('[game/client/js/game/market.js] Error:', err);
        showNotification(String(err && err.message || t('market.cancel_failed')), 'error');
        setEnabled(btn, true);
    }
}

function showLot(lot) {
    if (!ctrl) return;
    playSfx('sfx_select');
    activeLot = lot;
    const resource = resourceById(lot.resource_id) || activeResource;
    lotIconEl.replaceChildren(resourceIcon(resource));
    lotNameEl.textContent = resourceName(resource);
    lotSellerEl.textContent = t('market.seller', { name: lot.username || t('market.unknown') });
    lotPriceEl.textContent = t('market.price_unit', { count: fmt(lot.price) });
    lotAmountEl.textContent = t('market.available', { count: fmt(lot.amount) });
    lotBuyInput.value = '';
    lotBuyInput.max = String(lot.amount);
    updateLotCost();

    const own = user && typeof user.id === 'number' && user.id === lot.seller_id;
    lotBuyBlock.hidden = own;
    lotOwnBlock.hidden = !own;

    showScreen(screenLot);
}

function buildLotScreen() {
    screenLot = el('div', 'panel-screen market-screen');

    const card = el('div', 'market-card');

    const head = el('div', 'market-card-head');
    lotIconEl = el('span', 'market-card-icon');
    head.appendChild(lotIconEl);
    lotNameEl = el('span', 'market-card-name', '');
    head.appendChild(lotNameEl);
    card.appendChild(head);

    const info = el('div', 'market-card-info');
    lotSellerEl = el('span', 'market-card-line', '');
    lotPriceEl = el('span', 'market-card-line', '');
    lotAmountEl = el('span', 'market-card-line', '');
    info.appendChild(lotSellerEl);
    info.appendChild(lotPriceEl);
    info.appendChild(lotAmountEl);
    card.appendChild(info);

    lotBuyBlock = el('div', 'market-card-block');
    lotBuyInput = el('input', 'market-res-input market-card-input');
    lotBuyInput.type = 'number';
    lotBuyInput.min = '1';
    lotBuyInput.step = '1';
    lotBuyInput.inputMode = 'numeric';
    lotBuyInput.placeholder = '1';
    lotBuyInput.setAttribute('aria-label', t('market.buy_amount'));
    lotBuyInput.addEventListener('input', updateLotCost);
    lotBuyBlock.appendChild(lotBuyInput);
    lotCostEl = el('span', 'market-card-line', '');
    lotBuyBlock.appendChild(lotCostEl);
    lotBuyBtn = el('button', 'market-btn market-btn-primary', t('market.buy'));
    lotBuyBtn.type = 'button';
    appendEnergyCost(lotBuyBtn, ENERGY_COST);
    lotBuyBtn.addEventListener('click', buyLot);
    lotBuyBlock.appendChild(lotBuyBtn);
    card.appendChild(lotBuyBlock);

    lotOwnBlock = el('div', 'market-card-block');
    lotGainEl = el('span', 'market-card-line', '');
    lotOwnBlock.appendChild(lotGainEl);
    lotOwnBlock.appendChild(el('p', 'market-note', t('market.cancel_note')));
    lotCancelBtn = el('button', 'market-btn market-btn-danger', t('market.cancel'));
    lotCancelBtn.type = 'button';
    appendEnergyCost(lotCancelBtn, ENERGY_COST);
    lotCancelBtn.addEventListener('click', () => cancelLot(activeLot ? activeLot.id : 0, lotCancelBtn));
    lotOwnBlock.appendChild(lotCancelBtn);
    card.appendChild(lotOwnBlock);

    screenLot.appendChild(card);
}

function updateCreatePreview() {
    const owned = ownedOf(activeResource);
    clampInput(createAmountInput, owned);
    createAmountInput.max = String(owned);
    const amount = parseInputValue(createAmountInput, owned);
    const price = parseInputValue(createPriceInput, MAX_PRICE);
    const cost = amount * price;
    createCostEl.textContent = t('market.create_cost', { count: fmt(cost) });
    createGainEl.textContent = t('market.create_gain', { count: fmt(saleGain(cost)) });

    const limit = user && typeof user.limit_money === 'number' ? user.limit_money : 0;
    createLimitEl.textContent = t('market.create_limit', { count: fmt(limit) });
    setEnabled(createSubmitBtn, amount > 0 && price > 0 && cost <= limit);
}

async function submitCreate() {
    if (!createSubmitBtn || createSubmitBtn.disabled) return;
    const amount = parseInputValue(createAmountInput, MAX_AMOUNT);
    const price = parseInputValue(createPriceInput, MAX_PRICE);
    if (amount <= 0 || price <= 0) return;

    setEnabled(createSubmitBtn, false);
    try {
        await sendAsyncMessage('market_create', { resource: activeResource.key, amount: amount, price: price });
        showNotification(t('market.created'), 'success', { silent: true });
        playStinger('stg_claim');
        createAmountInput.value = '';
        createPriceInput.value = '';
        await refreshUser();
        await loadMarket();
        showMain();
    } catch (err) {
        console.error('[game/client/js/game/market.js] Error:', err);
        showNotification(String(err && err.message || t('market.create_failed')), 'error');
        setEnabled(createSubmitBtn, true);
        updateCreatePreview();
    }
}

function showCreate() {
    if (!ctrl) return;
    createIconEl.replaceChildren(resourceIcon(activeResource));
    createNameEl.textContent = resourceName(activeResource);
    createAmountInput.value = '';
    createPriceInput.value = '';
    updateCreatePreview();
    showScreen(screenCreate);
}

function buildCreateScreen() {
    screenCreate = el('div', 'panel-screen market-screen');

    screenCreate.appendChild(el('p', 'market-note', t('market.commission_note')));

    const head = el('div', 'market-card-head');
    createIconEl = el('span', 'market-card-icon');
    head.appendChild(createIconEl);
    createNameEl = el('span', 'market-card-name', '');
    head.appendChild(createNameEl);
    screenCreate.appendChild(head);

    createAmountInput = el('input', 'market-res-input market-card-input');
    createAmountInput.type = 'number';
    createAmountInput.min = '1';
    createAmountInput.max = String(MAX_AMOUNT);
    createAmountInput.step = '1';
    createAmountInput.inputMode = 'numeric';
    createAmountInput.placeholder = t('market.create_amount');
    createAmountInput.setAttribute('aria-label', t('market.create_amount'));
    createAmountInput.addEventListener('input', updateCreatePreview);
    screenCreate.appendChild(createAmountInput);

    createPriceInput = el('input', 'market-res-input market-card-input');
    createPriceInput.type = 'number';
    createPriceInput.min = '1';
    createPriceInput.max = String(MAX_PRICE);
    createPriceInput.step = '1';
    createPriceInput.inputMode = 'numeric';
    createPriceInput.placeholder = t('market.create_price');
    createPriceInput.setAttribute('aria-label', t('market.create_price'));
    createPriceInput.addEventListener('input', updateCreatePreview);
    screenCreate.appendChild(createPriceInput);

    const preview = el('div', 'market-card-info');
    createCostEl = el('span', 'market-card-line', '');
    createGainEl = el('span', 'market-card-line', '');
    preview.appendChild(createCostEl);
    preview.appendChild(createGainEl);
    screenCreate.appendChild(preview);

    createLimitEl = el('p', 'market-note', '');
    screenCreate.appendChild(createLimitEl);

    createSubmitBtn = el('button', 'market-btn market-btn-primary', t('market.create_submit'));
    createSubmitBtn.type = 'button';
    createSubmitBtn.addEventListener('click', submitCreate);
    screenCreate.appendChild(createSubmitBtn);
}

async function cancelMyLot(lot, btn) {
    setEnabled(btn, false);
    try {
        const response = await sendAsyncMessage('market_cancel', { lot_id: lot.id });
        const refund = response && typeof response.data === 'number' ? response.data : 0;
        showNotification(t('market.cancelled', { count: fmt(refund) }), 'success');
        await refreshUser();
        await loadMy();
    } catch (err) {
        console.error('[game/client/js/game/market.js] Error:', err);
        showNotification(String(err && err.message || t('market.cancel_failed')), 'error');
        setEnabled(btn, true);
    }
}

function buildMyRow(lot) {
    const row = el('div', 'market-my-row');
    const resource = resourceById(lot.resource_id) || activeResource;

    const iconWrap = el('span', 'market-lot-icon');
    iconWrap.appendChild(resourceIcon(resource));
    row.appendChild(iconWrap);

    const info = el('div', 'market-my-info');
    info.appendChild(el('span', 'market-my-name', resourceName(resource)));
    info.appendChild(el('span', 'market-my-price', '×' + fmt(lot.price) + ' — ' + t('market.pieces', { count: fmt(lot.amount) })));
    row.appendChild(info);

    const cancelBtn = el('button', 'market-btn market-btn-danger market-my-cancel', t('market.cancel'));
    cancelBtn.type = 'button';
    appendEnergyCost(cancelBtn, ENERGY_COST);
    cancelBtn.addEventListener('click', () => cancelMyLot(lot, cancelBtn));
    row.appendChild(cancelBtn);

    return row;
}

async function loadMy() {
    myListEl.replaceChildren();
    myListEl.appendChild(el('p', 'market-empty', t('game.loading')));

    try {
        const response = await sendAsyncMessage('market_my');
        const items = response && Array.isArray(response.data) ? response.data : [];
        myListEl.replaceChildren();

        if (!items.length) {
            myListEl.appendChild(el('p', 'market-empty', t('market.my_empty')));
            return;
        }

        const frag = document.createDocumentFragment();
        for (let i = 0; i < items.length; i++) {
            frag.appendChild(buildMyRow(items[i]));
        }
        myListEl.appendChild(frag);
    } catch (err) {
        console.error('[game/client/js/game/market.js] Error:', err);
        myListEl.replaceChildren();
        myListEl.appendChild(el('p', 'market-empty', t('market.my_empty')));
        showNotification(String(err && err.message || t('market.my_failed')), 'error');
    }
}

function showMy() {
    if (!ctrl) return;
    showScreen(screenMy);
    loadMy();
}

function buildMyScreen() {
    screenMy = el('div', 'panel-screen market-screen');
    screenMy.appendChild(el('p', 'market-note', t('market.my_title')));
    myListEl = el('div', 'market-list');
    screenMy.appendChild(myListEl);
}

function switchResource(resource) {
    playSfx('sfx_tab');
    activeResource = resource;
    for (let i = 0; i < resourceTabBtns.length; i++) {
        resourceTabBtns[i].btn.classList.toggle('active', resourceTabBtns[i].resource.key === resource.key);
    }
    loadMarket();
}

function buildResourceTabs(parent) {
    const tabs = el('div', 'market-res-tabs');
    resourceTabBtns = [];

    for (let i = 0; i < RESOURCES.length; i++) {
        const resource = RESOURCES[i];
        const tabBtn = el('button', 'market-res-tab');
        tabBtn.type = 'button';
        tabBtn.appendChild(resourceIcon(resource));
        tabBtn.appendChild(el('span', 'market-res-tab-name', resourceName(resource)));
        tabBtn.addEventListener('click', () => switchResource(resource));
        tabs.appendChild(tabBtn);
        resourceTabBtns.push({ resource: resource, btn: tabBtn });
    }

    for (let i = 0; i < resourceTabBtns.length; i++) {
        resourceTabBtns[i].btn.classList.toggle('active', resourceTabBtns[i].resource.key === activeResource.key);
    }

    parent.appendChild(tabs);
}

function buildLotRow(lot) {
    const row = el('button', 'market-lot-row');
    row.type = 'button';

    const resource = resourceById(lot.resource_id) || activeResource;
    const iconWrap = el('span', 'market-lot-icon');
    iconWrap.appendChild(resourceIcon(resource));
    row.appendChild(iconWrap);

    row.appendChild(el('span', 'market-lot-price', '×' + fmt(lot.price)));
    row.appendChild(el('span', 'market-lot-amount', t('market.pieces', { count: fmt(lot.amount) })));
    row.appendChild(el('span', 'market-lot-arrow', '›'));

    row.addEventListener('click', () => showLot(lot));
    return row;
}

function renderMarketList() {
    marketListEl.replaceChildren();

    if (!lots.length) {
        marketListEl.appendChild(el('p', 'market-empty', t('market.empty')));
        return;
    }

    const groups = new Map();

    for (let i = 0; i < lots.length; i++) {
        const lot = lots[i];
        const key = String(lot.seller_id);
        let group = groups.get(key);
        if (!group) {
            group = { username: lot.username, lots: [] };
            groups.set(key, group);
        }
        group.lots.push(lot);
    }

    const frag = document.createDocumentFragment();

    for (const [sellerId, group] of groups) {
        const div = el('div', 'market-group');
        div.dataset.sellerId = sellerId;
        div.appendChild(el('div', 'market-group-head', group.username || t('market.unknown')));
        for (let i = 0; i < group.lots.length; i++) {
            div.appendChild(buildLotRow(group.lots[i]));
        }
        frag.appendChild(div);
    }

    marketListEl.appendChild(frag);
}

async function loadMarket() {
    if (loading || !marketListEl) return;
    loading = true;
    marketListEl.replaceChildren();
    marketListEl.appendChild(el('p', 'market-empty', t('game.loading')));

    try {
        const payload = { resource: activeResource.key };
        const maxPrice = parseInputValue(marketFilterInput, MAX_PRICE);
        if (maxPrice > 0) payload.max_price = maxPrice;
        const response = await sendAsyncMessage('market_list', payload);
        lots = response && Array.isArray(response.data) ? response.data : [];
        renderMarketList();
    } catch (err) {
        console.error('[game/client/js/game/market.js] Error:', err);
        lots = [];
        if (marketListEl) {
            marketListEl.replaceChildren();
            marketListEl.appendChild(el('p', 'market-empty', t('market.empty')));
        }
        showNotification(String(err && err.message || t('market.list_failed')), 'error');
    } finally {
        loading = false;
    }
}

function buildMarketScreen(parent) {
    buildResourceTabs(parent);

    const toolbar = el('div', 'market-toolbar');
    marketFilterInput = el('input', 'market-filter');
    marketFilterInput.type = 'number';
    marketFilterInput.min = '1';
    marketFilterInput.max = String(MAX_PRICE);
    marketFilterInput.step = '1';
    marketFilterInput.inputMode = 'numeric';
    marketFilterInput.placeholder = t('market.filter_placeholder');
    marketFilterInput.setAttribute('aria-label', t('market.filter_placeholder'));
    marketFilterInput.addEventListener('change', loadMarket);
    toolbar.appendChild(marketFilterInput);

    const myBtn = el('button', 'market-btn', t('market.my_goods'));
    myBtn.type = 'button';
    myBtn.addEventListener('click', showMy);
    toolbar.appendChild(myBtn);
    parent.appendChild(toolbar);

    const createBtn = el('button', 'market-btn market-btn-primary market-create-open', t('market.create_open'));
    createBtn.type = 'button';
    createBtn.addEventListener('click', showCreate);
    parent.appendChild(createBtn);

    marketListEl = el('div', 'market-list');
    marketListEl.appendChild(el('p', 'market-empty', t('game.loading')));
    parent.appendChild(marketListEl);
}

function switchTab(tabName) {
    playSfx('sfx_tab');
    const instantPane = screenMain.querySelector('[data-role="instant-pane"]');
    const marketPane = screenMain.querySelector('[data-role="market-pane"]');
    const instantTabBtn = screenMain.querySelector('[data-role="tab-instant"]');
    const marketTabBtn = screenMain.querySelector('[data-role="tab-market"]');

    instantPane.hidden = tabName !== 'instant';
    marketPane.hidden = tabName !== 'market';
    instantTabBtn.classList.toggle('active', tabName === 'instant');
    marketTabBtn.classList.toggle('active', tabName === 'market');

    if (tabName === 'market') loadMarket();
}

function buildMainScreen() {
    screenMain = el('div', 'panel-screen market-screen');

    const tabs = el('div', 'market-tabs');
    const instantTabBtn = el('button', 'market-tab active', t('market.tab_instant'));
    instantTabBtn.type = 'button';
    instantTabBtn.dataset.role = 'tab-instant';
    instantTabBtn.addEventListener('click', () => switchTab('instant'));
    const marketTabBtn = el('button', 'market-tab', t('market.tab_market'));
    marketTabBtn.type = 'button';
    marketTabBtn.dataset.role = 'tab-market';
    marketTabBtn.addEventListener('click', () => switchTab('market'));
    tabs.appendChild(instantTabBtn);
    tabs.appendChild(marketTabBtn);
    screenMain.appendChild(tabs);

    const instantPane = el('div', 'market-pane');
    instantPane.dataset.role = 'instant-pane';
    buildInstantScreen(instantPane);
    screenMain.appendChild(instantPane);

    const marketPane = el('div', 'market-pane');
    marketPane.dataset.role = 'market-pane';
    marketPane.hidden = true;
    buildMarketScreen(marketPane);
    screenMain.appendChild(marketPane);
}

function showScreen(screen) {
    if (!ctrl) return;
    ctrl.showScreen(screen);
    currentScreen = screen;
}

function showMain() {
    showScreen(screenMain);
}

function goBack() {
    if (currentScreen && currentScreen !== screenMain) showMain();
    else if (ctrl) ctrl.close();
}

function resetState() {
    ctrl = null;
    ctx = null;
    user = null;
    screenMain = null;
    screenLot = null;
    screenCreate = null;
    screenMy = null;
    currentScreen = null;
    activeResource = RESOURCES[0];
    activeLot = null;
    lots = [];
    loading = false;
    instantRows = new Map();
    instantTotalEl = null;
    instantRoomEl = null;
    instantSellBtn = null;
    resourceTabBtns = [];
    marketListEl = null;
    marketFilterInput = null;
    lotIconEl = null;
    lotNameEl = null;
    lotSellerEl = null;
    lotPriceEl = null;
    lotAmountEl = null;
    lotBuyInput = null;
    lotCostEl = null;
    lotGainEl = null;
    lotBuyBtn = null;
    lotCancelBtn = null;
    lotBuyBlock = null;
    lotOwnBlock = null;
    createIconEl = null;
    createNameEl = null;
    createAmountInput = null;
    createPriceInput = null;
    createCostEl = null;
    createGainEl = null;
    createLimitEl = null;
    createSubmitBtn = null;
    myListEl = null;
}

function open(context) {
    if (ctrl || !document.body) return;
    ctx = context || {};
    user = ctx.getUser ? ctx.getUser() : null;

    ctrl = createPanel({
        width: PANEL_WIDTH,
        title: t('market.title'),
        subtitle: t('market.subtitle'),
        id: 'market-title',
        scene: 'market',
        glyph,
        backHandler: goBack,
        onEscape: goBack,
        onClose: resetState
    });

    buildMainScreen();
    buildLotScreen();
    buildCreateScreen();
    buildMyScreen();

    ctrl.addScreen(screenMain);
    ctrl.addScreen(screenLot);
    ctrl.addScreen(screenCreate);
    ctrl.addScreen(screenMy);
    showMain();

    ctrl.focus(instantSellBtn);
    ctrl.open();

    updateInstant();
}

export function openMarket(context) {
    open(context);
}